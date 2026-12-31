module ApiSpec (spec) where

import App.Api (Env (..), application)
import App.Store (migrate)
import Booking.Rules (RuleBook)
import Control.Concurrent.Async (forConcurrently)
import Control.Exception (bracket, bracket_)
import Control.Monad (forM_, void)
import Data.Aeson
import Data.Aeson.Key qualified as Key
import Data.Aeson.KeyMap qualified as KeyMap
import Data.ByteString (ByteString)
import Data.ByteString.Char8 qualified as Bytes
import Data.ByteString.Lazy qualified as Lazy
import Data.Foldable (toList)
import Data.IORef
import Data.List (sort)
import Data.Maybe (fromMaybe)
import Data.Pool (defaultPoolConfig, destroyAllResources, newPool, withResource)
import Data.String (fromString)
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Text.Encoding (encodeUtf8)
import Data.Time
import Database.PostgreSQL.Simple
import Network.HTTP.Types (methodPost, statusCode)
import Network.Wai (defaultRequest, requestHeaders, requestMethod)
import Network.Wai.Test
import Test.Hspec

-- | A running application with its own empty database, and a clock we can set.
data World = World
  { env :: Env
  , clock :: IORef UTCTime
  }

spec :: String -> RuleBook -> Spec
spec server book = around (withWorld server book) $ do
  describe "the database" $ do
    it "refuses to change or remove events" $ \world -> do
      company <- newCompany world "CashBasis"
      void (newInvoice world company "2025-01-05" (work "2025-01-05" 100000))
      forM_ ["update events set applies_on = '2020-01-01'", "delete from events", "truncate events"] $ \statement ->
        withResource world.env.pool (\db -> execute_ db statement) `shouldThrow` \e ->
          sqlErrorMsg e == "events can only be added"

    it "can be set up twice without harm" $ \world ->
      withResource world.env.pool (`migrate` "db")

  describe "companies" $ do
    it "are listed after they are created" $ \world -> do
      void (newCompany world "CashBasis")
      void (newCompany world "AccrualBasis")
      (status, body) <- get world "/companies"
      status `shouldBe` 200
      map (at ["company", "wants"]) (items body) `shouldBe` ["CashBasis", "AccrualBasis"]

    it "are refused with a reason when they cannot work" $ \world ->
      post world "/companies" (companyWith "CashBasis" 2010)
        `shouldReturn` (422, refused "There are no rules for US in 2010.")

  describe "invoices" $ do
    it "go from draft to paid, and keep their history" $ \world -> do
      company <- newCompany world "CashBasis"
      invoice <- newInvoice world company "2025-01-05" (work "2025-01-05" 100000)
      (_, issued) <- send world invoice 1 "2025-01-05" issue
      at ["summary", "number"] issued `shouldBe` "2025-0001"
      (_, paid) <- send world invoice 2 "2025-01-20" (pay 100000)
      at ["summary", "status"] paid `shouldBe` "Settled"
      map (at ["event", "type"]) (items (at ["history"] paid)) `shouldBe` ["Drafted", "Issued", "PaymentReceived"]
      get world ("/invoices/" <> shown invoice) `shouldReturn` (200, paid)
      (_, list) <- get world ("/companies/" <> shown company <> "/invoices")
      map (at ["summary"]) (items list) `shouldBe` [at ["summary"] paid]

    it "are numbered per company and year, and a refused request uses no number" $ \world -> do
      company <- newCompany world "CashBasis"
      other <- newCompany world "CashBasis"
      let issueOne c on terms = do
            invoice <- newInvoice world c on terms
            (_, body) <- send world invoice 1 on issue
            pure (at ["summary", "number"] body)
      issueOne company "2025-01-05" (work "2025-01-05" 100) `shouldReturn` "2025-0001"
      issueOne company "2025-01-06" (workIn "TX" "2025-01-05" 100) `shouldReturn` Null
      issueOne company "2025-01-07" (work "2025-01-05" 100) `shouldReturn` "2025-0002"
      issueOne company "2026-01-07" (work "2026-01-05" 100) `shouldReturn` "2026-0001"
      issueOne other "2025-01-07" (work "2025-01-05" 100) `shouldReturn` "2025-0001"

    it "get numbers without gaps or doubles when issued at the same moment" $ \world -> do
      company <- newCompany world "CashBasis"
      drafts <- mapM (\_ -> newInvoice world company "2025-01-05" (work "2025-01-05" 100)) [1 .. 20 :: Int]
      numbers <- forConcurrently drafts $ \invoice -> at ["summary", "number"] . snd <$> send world invoice 1 "2025-01-05" issue
      sort numbers `shouldBe` [String ("2025-00" <> Text.justifyRight 2 '0' (shown n)) | n <- [1 .. 20 :: Int]]

    it "take only one of several requests made from the same state" $ \world -> do
      company <- newCompany world "CashBasis"
      invoice <- newInvoice world company "2025-01-05" (work "2025-01-05" 100000)
      void (send world invoice 1 "2025-01-05" issue)
      statuses <- forConcurrently [1 .. 10 :: Int] $ \_ -> fst <$> send world invoice 2 "2025-01-20" (pay 100)
      sort statuses `shouldBe` 200 : replicate 9 409
      (_, body) <- get world ("/invoices/" <> shown invoice)
      length (items (at ["history"] body)) `shouldBe` 3

  describe "problems" $ do
    it "say what is wrong with a request that breaks a rule" $ \world -> do
      company <- newCompany world "CashBasis"
      invoice <- newInvoice world company "2025-01-05" (work "2025-01-05" 123450)
      void (send world invoice 1 "2025-01-05" issue)
      send world invoice 2 "2025-01-20" (pay 200000)
        `shouldReturn` (422, refused "Only 1,234.50 is left to settle on this invoice.")
      send world invoice 2 "2027-01-01" (pay 100)
        `shouldReturn` (422, refused "2027-01-01 is in the future.")

    it "say when something does not exist" $ \world -> do
      (status, body) <- get world "/invoices/999"
      (status, at ["reason"] body) `shouldBe` (404, "NotFound")
      map fst <$> mapM (get world) ["/companies/999/invoices", "/companies/999/overview", "/companies/999/reports/2025", "/nowhere"]
        `shouldReturn` [404, 404, 404, 404]

    it "have the same shape when the request cannot be read" $ \world -> do
      (status, body) <- post world "/companies" (object ["name" .= ("x" :: Text)])
      (status, at ["reason"] body) `shouldBe` (400, "Unreadable")
      company <- newCompany world "CashBasis"
      (status', body') <- get world ("/companies/" <> shown company <> "/reports/2025?asIfAlways=barter")
      (status', at ["reason"] body') `shouldBe` (400, "Unreadable")

  describe "reports" $ do
    it "follow the company's method, and compare with the other one" $ \world -> do
      company <- newCompany world "CashBasis"
      invoice <- newInvoice world company "2024-12-20" (work "2024-12-15" 100000)
      void (send world invoice 1 "2024-12-20" issue)
      void (send world invoice 2 "2025-02-10" (pay 100000))
      let sales year query = at ["totals", "sales"] . snd <$> get world ("/companies/" <> shown company <> "/reports/" <> year <> query)
      mapM (`sales` "") ["2024", "2025"] `shouldReturn` [Number 0, Number 100000]
      mapM (`sales` "?asIfAlways=accrual") ["2024", "2025"] `shouldReturn` [Number 100000, Number 0]

    it "can be seen as they stood before a payment was entered" $ \world -> do
      company <- newCompany world "CashBasis"
      invoice <- newInvoice world company "2025-01-05" (work "2025-01-05" 100000)
      void (send world invoice 1 "2025-01-05" issue)
      writeIORef world.clock (noonOn 2027 1 1)
      void (send world invoice 2 "2025-02-10" (pay 100000))
      let sales query = at ["totals", "sales"] . snd <$> get world ("/companies/" <> shown company <> "/reports/2025" <> query)
      sales "" `shouldReturn` Number 100000
      sales "?asOf=2026-12-31T23:00:00Z" `shouldReturn` Number 0

    it "come as an overview from the first year to the last year with rules" $ \world -> do
      company <- newCompany world "CashBasis"
      (_, body) <- get world ("/companies/" <> shown company <> "/overview")
      map (at ["year"]) (items body) `shouldBe` map toJSON [2020 .. 2027 :: Int]

  it "shows the rule book" $ \world -> do
    (_, body) <- get world "/rules/US"
    map (at ["year"]) (items body) `shouldBe` map toJSON [2019 .. 2027 :: Int]

withWorld :: String -> RuleBook -> (World -> IO ()) -> IO ()
withWorld server book run = do
  name <- (\t -> "revenue_booking_test_" <> filter (`elem` ['0' .. '9']) (show (diffUTCTime t (UTCTime (ModifiedJulianDay 0) 0)))) <$> getCurrentTime
  let onServer statement = bracket (connectPostgreSQL (Bytes.pack server)) close (\db -> void (execute_ db (fromString statement)))
      connectToTest = connectPostgreSQL (databaseUrl name)
  bracket_ (onServer ("create database " <> name)) (onServer ("drop database " <> name <> " with (force)")) $ do
    clock <- newIORef (noonOn 2026 12 31)
    bracket (newPool (defaultPoolConfig connectToTest close 30 8)) destroyAllResources $ \pool -> do
      withResource pool (`migrate` "db")
      run World {env = Env {pool, book, now = readIORef clock}, clock}
 where
  -- The same server, another database.
  databaseUrl name = Bytes.pack (reverse (drop 1 (dropWhile (/= '/') (reverse server))) <> "/" <> name)

noonOn :: Integer -> Int -> Int -> UTCTime
noonOn y m d = UTCTime (fromGregorian y m d) (12 * 60 * 60)

-- Requests

get :: World -> Text -> IO (Int, Value)
get world path = answer world (request (setPath defaultRequest (url path)))

post :: World -> Text -> Value -> IO (Int, Value)
post world path body =
  answer world . srequest $
    SRequest (setPath defaultRequest {requestMethod = methodPost, requestHeaders = [("Content-Type", "application/json")]} (url path)) (encode body)

url :: Text -> ByteString
url path = encodeUtf8 ("/api" <> path)

answer :: World -> Session SResponse -> IO (Int, Value)
answer world session = do
  response <- runSession session (application world.env)
  case eitherDecode (simpleBody response) of
    Right body -> pure (statusCode (simpleStatus response), body)
    Left e -> fail (e <> " in " <> show (Lazy.take 200 (simpleBody response)))

newCompany :: World -> Text -> IO Value
newCompany world wants = at ["id"] . snd <$> post world "/companies" (companyWith wants 2020)

newInvoice :: World -> Value -> Text -> Value -> IO Value
newInvoice world company on terms =
  at ["id"] . snd <$> post world ("/companies/" <> shown company <> "/invoices") (object ["on" .= on, "terms" .= terms])

send :: World -> Value -> Int -> Text -> Value -> IO (Int, Value)
send world invoice seen on command =
  post world ("/invoices/" <> shown invoice <> "/commands") (object ["on" .= on, "eventsSeen" .= seen, "command" .= command])

-- What is sent

companyWith :: Text -> Int -> Value
companyWith wants startedIn =
  object
    [ "name" .= ("Studio" :: Text)
    , "about" .= ("" :: Text)
    , "jurisdiction" .= ("US" :: Text)
    , "kind" .= ("Corporation" :: Text)
    , "startedIn" .= startedIn
    , "wants" .= wants
    , "prepayments" .= ("DeferToNextYear" :: Text)
    ]

-- | One day of work in California, which does not tax it.
work :: Text -> Int -> Value
work = workIn "CA"

workIn :: Text -> Text -> Int -> Value
workIn region on price =
  object
    [ "customer" .= object ["name" .= ("Acme" :: Text), "region" .= region]
    , "work" .= object ["from" .= on, "to" .= on]
    , "lines" .= [object ["description" .= ("Work" :: Text), "category" .= ("itServices" :: Text), "net" .= price]]
    , "paymentDays" .= (30 :: Int)
    ]

issue :: Value
issue = object ["type" .= ("Issue" :: Text)]

pay :: Int -> Value
pay amount = object ["type" .= ("RecordPayment" :: Text), "value" .= amount]

refused :: Text -> Value
refused message = object ["reason" .= ("Refused" :: Text), "message" .= message]

-- What comes back

-- | A value inside nested objects, or null when it is not there.
at :: [Text] -> Value -> Value
at path value = foldl step value path
 where
  step (Object fields) key = fromMaybe Null (KeyMap.lookup (Key.fromText key) fields)
  step _ _ = Null

items :: Value -> [Value]
items = \case
  Array values -> toList values
  _ -> []

shown :: (ToJSON a) => a -> Text
shown = Text.pack . Bytes.unpack . Lazy.toStrict . encode
