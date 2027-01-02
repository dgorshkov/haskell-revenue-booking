module ApiSpec (spec) where

import App.Demo (addDemo)
import App.Env
import App.Server (application)
import App.Store (migrate)
import Booking.Rules (RuleBook)
import Control.Concurrent.Async (forConcurrently)
import Control.Exception (bracket, bracket_)
import Control.Monad (forM_, void)
import Data.Aeson
import Data.Aeson.Key qualified as Key
import Data.Aeson.KeyMap qualified as KeyMap
import Data.Aeson.Types (Pair)
import Data.ByteString (ByteString)
import Data.ByteString.Char8 qualified as Bytes
import Data.ByteString.Lazy qualified as Lazy
import Data.Foldable (toList)
import Data.IORef
import Data.List (nub, sort)
import Data.Maybe (fromMaybe)
import Data.Pool (defaultPoolConfig, destroyAllResources, newPool, withResource)
import Data.String (fromString)
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Text.Encoding (encodeUtf8)
import Data.Time
import Database.PostgreSQL.Simple
import Network.HTTP.Types (Method, methodPost, methodPut, statusCode)
import Network.Wai (RequestBodyLength (..), requestBodyLength, requestHeaders, requestMethod)
import Network.Wai.Test
import Test.Hspec

-- | A running application with its own empty database, and a clock we can set.
data World = World
  { env :: Env
  , clock :: IORef UTCTime
  }

spec :: String -> RuleBook -> Spec
spec server ruleBook = around (withWorld server ruleBook) $ do
  describe "the database" $ do
    it "refuses to change or remove events" $ \world -> do
      company <- newCompany world "CashBasis"
      void (newInvoice world company "2025-01-05" (work "2025-01-05" 100000))
      forM_ ["update events set applies_on = '2020-01-01'", "delete from events", "truncate events"] $ \statement ->
        withResource world.env.pool (\db -> execute_ db statement) `shouldThrow` \e ->
          sqlErrorMsg e == "events can only be added"

    it "can be set up twice without harm" $ \world ->
      withResource world.env.pool (`migrate` "db")

    it "can close its connections without anybody noticing" $ \world -> do
      let together = forConcurrently [1 .. 6 :: Int] . const
      void $ together (withResource world.env.pool (\db -> query_ db "select pg_sleep(0.1)::text" :: IO [Only Text]))
      closed <- withResource world.env.pool $ \db ->
        query_ db "select pg_terminate_backend(pid) from pg_stat_activity where datname = current_database() and pid <> pg_backend_pid()"
      closed `shouldBe` replicate 5 (Only True)
      map fst <$> together (get world "/companies") `shouldReturn` replicate 6 200

    it "brings companies from an earlier version up to date" $ \world -> do
      withResource world.env.pool $ \db -> do
        void $ execute_ db "insert into companies (details) values \
          \('{\"name\": \"Old\", \"about\": \"\", \"jurisdiction\": \"US\", \"kind\": \"Corporation\", \"startedIn\": 2019, \
          \\"wants\": \"CashBasis\", \"prepayments\": \"DeferToNextYear\"}')"
        void $ execute_ db "delete from migrations where name = '002-prepayments.sql'"
        migrate db "db"
      (status, body) <- get world "/companies"
      (status, map (at ["company", "prepayments"]) (items body)) `shouldBe` (200, ["Defer"])

    it "keeps the invoices from before requests had names" $ \world -> do
      company <- newCompany world "CashBasis"
      withResource world.env.pool $ \db -> do
        void $ execute_ db "alter table invoices drop column request"
        void $ execute_ db "delete from migrations where name = '003-requests.sql'"
        void $ execute_ db "insert into invoices (company_id) select id from companies, generate_series(1, 2)"
        void $
          execute
            db
            "insert into events (invoice_id, sequence, applies_on, recorded_at, event) select id, 1, '2025-01-05', now(), ? from invoices"
            (Only (object ["type" .= ("Drafted" :: Text), "value" .= work "2025-01-05" 100000]))
        migrate db "db"
      void (newInvoice world company "2025-01-05" (work "2025-01-05" 100000))
      numberOfInvoices world company `shouldReturn` 3

  describe "companies" $ do
    it "are listed after they are created" $ \world -> do
      void (newCompany world "CashBasis")
      void (newCompany world "AccrualBasis")
      (status, body) <- get world "/companies"
      status `shouldBe` 200
      map (at ["company", "wants"]) (items body) `shouldBe` ["CashBasis", "AccrualBasis"]
      map (at ["currency"]) (items body) `shouldBe` ["USD", "USD"]

    it "are refused with a reason when they cannot work" $ \world ->
      post world "/companies" (companyWith "CashBasis" 2010)
        `shouldReturn` (422, refused "There are no rules for US in 2010.")

  describe "invoices" $ do
    it "go from draft to paid, and keep their history" $ \world -> do
      company <- newCompany world "CashBasis"
      invoice <- newInvoice world company "2025-01-05" (work "2025-01-05" 100000)
      (_, issued) <- issue world invoice 1 "2025-01-05"
      at ["summary", "number"] issued `shouldBe` "2025-0001"
      (_, paid) <- pay world invoice 2 "2025-01-20" 100000
      at ["summary", "status"] paid `shouldBe` "Settled"
      at ["version"] paid `shouldBe` Number 3
      at ["payments"] paid `shouldBe` toJSON [object ["on" .= ("2025-01-20" :: Text), "amount" .= (100000 :: Int)]]
      map (at ["kind"]) (items (at ["activity"] paid)) `shouldBe` ["DraftSaved", "Issued", "PaymentReceived"]
      get world ("/invoices/" <> shown invoice) `shouldReturn` (200, paid)
      (_, list) <- get world ("/companies/" <> shown company <> "/invoices")
      map (at ["summary"]) (items list) `shouldBe` [at ["summary"] paid]

    it "tell their history by date, and by order of entry within a day" $ \world -> do
      company <- newCompany world "CashBasis"
      invoice <- newInvoice world company "2025-01-05" (work "2025-01-05" 100000)
      void (issue world invoice 1 "2025-01-05")
      void (pay world invoice 2 "2025-02-01" 50000)
      (_, credited) <- change world invoice "credit-notes" 3 "2025-01-20" ["amount" .= (1000 :: Int), "reason" .= ("Delivered late" :: Text)]
      map (\a -> (at ["on"] a, at ["kind"] a)) (items (at ["activity"] credited))
        `shouldBe` [("2025-01-05", "DraftSaved"), ("2025-01-05", "Issued"), ("2025-01-20", "CreditNoteIssued"), ("2025-02-01", "PaymentReceived")]

    it "say what can be done with them, and in which years they count" $ \world -> do
      company <- newCompany world "CashBasis"
      invoice <- newInvoice world company "2024-12-20" (work "2024-12-15" 100000)
      (_, draft) <- get world ("/invoices/" <> shown invoice)
      (at ["actions"] draft, at ["recognition"] draft) `shouldBe` (toJSON ["Edit", "Issue" :: Text], Null)
      void (issue world invoice 1 "2024-12-20")
      (_, paid) <- pay world invoice 2 "2025-02-10" 100000
      at ["actions"] paid `shouldBe` toJSON ["Edit" :: Text]
      let whole year = object ["years" .= [object ["year" .= (year :: Int), "amount" .= (100000 :: Int)]], "awaitingPayment" .= (0 :: Int)]
      at ["recognition"] paid `shouldBe` object ["cash" .= whole 2025, "accrual" .= whole 2024]

    it "are corrected by changing the draft and issuing again" $ \world -> do
      company <- newCompany world "CashBasis"
      invoice <- newInvoice world company "2025-01-05" (work "2025-01-05" 100000)
      (_, saved) <- saveContent world invoice 1 "2025-01-05" (work "2025-01-05" 150000)
      map (\total -> at ["summary", total] saved) ["netTotal", "salesTaxTotal", "grossTotal", "outstanding"]
        `shouldBe` [Number 150000, Null, Null, Null]
      at ["pendingEdit"] saved `shouldBe` Null
      void (issue world invoice 2 "2025-01-05")
      (_, changed) <- saveContent world invoice 3 "2025-01-08" (work "2025-01-05" 200000)
      (at ["summary", "grossTotal"] changed, at ["pendingEdit"] changed) `shouldBe` (Number 150000, work "2025-01-05" 200000)
      (_, reissued) <- issue world invoice 4 "2025-01-09"
      (at ["summary", "grossTotal"] reissued, at ["pendingEdit"] reissued, at ["summary", "number"] reissued)
        `shouldBe` (Number 200000, Null, "2025-0001")
      issue world invoice 5 "2025-01-10" `shouldReturn` (422, refused "There is no pending edit to issue.")

    it "go back to what the customer has when an edit is discarded" $ \world -> do
      company <- newCompany world "CashBasis"
      invoice <- newInvoice world company "2025-01-05" (work "2025-01-05" 100000)
      void (issue world invoice 1 "2025-01-05")
      (_, changed) <- saveContent world invoice 2 "2025-01-08" (work "2025-01-05" 200000)
      items (at ["actions"] changed) `shouldContain` ["DiscardEdit"]
      issue world invoice 3 "2025-01-07"
        `shouldReturn` (422, refused "This version was saved on 2025-01-08. The date cannot be earlier.")
      (status, body) <- change world invoice "discard-edit" 3 "2025-01-09" []
      (status, at ["pendingEdit"] body, at ["summary", "grossTotal"] body) `shouldBe` (200, Null, Number 100000)
      map (at ["kind"]) (items (at ["activity"] body)) `shouldBe` ["DraftSaved", "Issued", "EditSaved", "EditDiscarded"]
      items (at ["actions"] body) `shouldNotContain` ["DiscardEdit"]
      saveContent world invoice 4 "2025-01-09" (work "2025-01-05" 100000) `shouldReturn` (422, refused "Nothing has changed.")

    it "can be credited, with a reason, or voided" $ \world -> do
      company <- newCompany world "CashBasis"
      credited <- newInvoice world company "2025-01-05" (work "2025-01-05" 100000)
      void (issue world credited 1 "2025-01-05")
      (_, body) <- change world credited "credit-notes" 2 "2025-01-08" ["amount" .= (20000 :: Int), "reason" .= ("Late" :: Text)]
      at ["summary", "outstanding"] body `shouldBe` Number 80000
      at ["creditNotes"] body
        `shouldBe` toJSON [object ["on" .= ("2025-01-08" :: Text), "amount" .= (20000 :: Int), "reason" .= ("Late" :: Text)]]
      mistake <- newInvoice world company "2025-01-05" (work "2025-01-05" 100000)
      void (issue world mistake 1 "2025-01-05")
      (_, voided) <- change world mistake "void" 2 "2025-01-08" ["reason" .= ("Sent twice" :: Text)]
      at ["summary", "status"] voided `shouldBe` "Void"
      map (at ["note"]) (items (at ["activity"] voided)) `shouldBe` [Null, Null, "Sent twice"]

    it "are numbered per company and year, and a refused request uses no number" $ \world -> do
      company <- newCompany world "CashBasis"
      other <- newCompany world "CashBasis"
      let issueOne c on content = do
            invoice <- newInvoice world c on content
            (_, body) <- issue world invoice 1 on
            pure (at ["summary", "number"] body)
      issueOne company "2025-01-05" (work "2025-01-05" 100) `shouldReturn` "2025-0001"
      issueOne company "2025-01-06" (workIn "TX" "2025-01-05" 100) `shouldReturn` Null
      issueOne company "2025-01-07" (work "2025-01-05" 100) `shouldReturn` "2025-0002"
      issueOne company "2026-01-07" (work "2026-01-05" 100) `shouldReturn` "2026-0001"
      issueOne other "2025-01-07" (work "2025-01-05" 100) `shouldReturn` "2025-0001"

    it "get numbers without gaps or doubles when issued at the same moment" $ \world -> do
      company <- newCompany world "CashBasis"
      drafts <- mapM (\_ -> newInvoice world company "2025-01-05" (work "2025-01-05" 100)) [1 .. 20 :: Int]
      numbers <- forConcurrently drafts $ \invoice -> at ["summary", "number"] . snd <$> issue world invoice 1 "2025-01-05"
      sort numbers `shouldBe` [numbered 2025 n | n <- [1 .. 20]]

    it "take only one of several requests made from the same state" $ \world -> do
      company <- newCompany world "CashBasis"
      invoice <- newInvoice world company "2025-01-05" (work "2025-01-05" 100000)
      void (issue world invoice 1 "2025-01-05")
      statuses <- forConcurrently [1 .. 10 :: Int] $ \_ -> fst <$> pay world invoice 2 "2025-01-20" 100
      sort statuses `shouldBe` 201 : replicate 9 409
      (_, body) <- get world ("/invoices/" <> shown invoice)
      (at ["version"] body, length (items (at ["payments"] body))) `shouldBe` (Number 3, 1)

  describe "a request for a new invoice" $ do
    it "that is sent twice gives the same invoice" $ \world -> do
      company <- newCompany world "CashBasis"
      requestId <- newRequestId world
      first <- create world company requestId "2025-01-05" (work "2025-01-05" 100000)
      fst first `shouldBe` 201
      create world company requestId "2025-01-05" (work "2025-01-05" 100000) `shouldReturn` first
      numberOfInvoices world company `shouldReturn` 1

    it "that is sent again later gives the invoice as it is by then" $ \world -> do
      company <- newCompany world "CashBasis"
      requestId <- newRequestId world
      (_, draft) <- create world company requestId "2025-01-05" (work "2025-01-05" 100000)
      void (saveContent world (at ["id"] draft) 1 "2025-01-05" (work "2025-01-05" 150000))
      (_, issued) <- issue world (at ["id"] draft) 2 "2025-01-05"
      create world company requestId "2025-01-05" (work "2025-01-05" 100000) `shouldReturn` (201, issued)

    it "that is sent many times at once adds one invoice" $ \world -> do
      company <- newCompany world "CashBasis"
      requestId <- newRequestId world
      answers <- forConcurrently [1 .. 20 :: Int] $ \_ -> create world company requestId "2025-01-05" (work "2025-01-05" 100000)
      map fst answers `shouldBe` replicate 20 201
      length (nub (map (at ["id"] . snd) answers)) `shouldBe` 1
      numberOfInvoices world company `shouldReturn` 1

    it "adds another invoice with the same content when it is another request" $ \world -> do
      company <- newCompany world "CashBasis"
      first <- newInvoice world company "2025-01-05" (work "2025-01-05" 100000)
      second <- newInvoice world company "2025-01-05" (work "2025-01-05" 100000)
      first `shouldNotBe` second
      numberOfInvoices world company `shouldReturn` 2

    it "that was refused can be corrected and sent again" $ \world -> do
      company <- newCompany world "CashBasis"
      requestId <- newRequestId world
      create world company requestId "2025-01-05" (work "2025-01-05" 0)
        `shouldReturn` (422, refused "Amounts have to be more than zero.")
      (status, body) <- create world company requestId "2025-01-05" (work "2025-01-05" 100000)
      (status, at ["summary", "netTotal"] body) `shouldBe` (201, Number 100000)
      numberOfInvoices world company `shouldReturn` 1

    it "is refused when it was saved with something else in it" $ \world -> do
      company <- newCompany world "CashBasis"
      requestId <- newRequestId world
      (_, saved) <- create world company requestId "2025-01-05" (work "2025-01-05" 100000)
      let conflict =
            ( 409
            , object
                [ "kind" .= ("Conflict" :: Text)
                , "message" .= ("This invoice is already saved, but not with these changes. Open it from the list and change it there." :: Text)
                ]
            )
      create world company requestId "2025-01-05" (work "2025-01-05" 200000) `shouldReturn` conflict
      create world company requestId "2025-01-06" (work "2025-01-05" 100000) `shouldReturn` conflict
      get world ("/invoices/" <> shown (at ["id"] saved)) `shouldReturn` (200, saved)
      numberOfInvoices world company `shouldReturn` 1

    it "has an id that counts for one company" $ \world -> do
      companies <- mapM (newCompany world) ["CashBasis", "CashBasis"]
      requestId <- newRequestId world
      forM_ companies $ \company -> void (create world company requestId "2025-01-05" (work "2025-01-05" 100000))
      mapM (numberOfInvoices world) companies `shouldReturn` [1, 1]

  describe "a sample year" $ do
    it "adds invoices that continue the numbering" $ \world -> do
      company <- newCompany world "CashBasis"
      invoice <- newInvoice world company "2025-01-05" (work "2025-01-05" 100000)
      void (issue world invoice 1 "2025-01-05")
      post world ("/companies/" <> shown company <> "/sample-years") (sampleOf "2026-12-31" 2025 40)
        `shouldReturn` (201, object ["added" .= (40 :: Int)])
      (_, list) <- get world ("/companies/" <> shown company <> "/invoices")
      sort (map (at ["summary", "number"]) (items list)) `shouldBe` [numbered 2025 n | n <- [1 .. 41]]

    it "leaves reports as they stood intact, whatever happens to its invoices afterwards" $ \world -> do
      company <- newCompany world "CashBasis"
      writeIORef world.clock (morningOf 2026 1 5)
      void (post world ("/companies/" <> shown company <> "/sample-years") (sampleOf "2026-01-05" 2026 40))
      (_, list) <- get world ("/companies/" <> shown company <> "/invoices")
      let ofToday = [at ["id"] i | i <- items list, at ["summary", "issuedOn"] i == "2026-01-05", at ["summary", "status"] i == "Unpaid"]
      ofToday `shouldNotBe` []
      writeIORef world.clock (UTCTime (fromGregorian 2026 1 5) (hours 9.25))
      map fst <$> mapM (\invoice -> change world invoice "void" 2 "2026-01-05" ["reason" .= ("Sent twice" :: Text)]) ofToday
        `shouldReturn` map (const 200) ofToday
      fst <$> get world ("/companies/" <> shown company <> "/reports/2026?asOf=2026-01-05T09:30:00Z") `shouldReturn` 200

    it "is refused for a year that has not started" $ \world -> do
      company <- newCompany world "CashBasis"
      post world ("/companies/" <> shown company <> "/sample-years") (sampleOf "2026-12-31" 2027 40)
        `shouldReturn` (422, refused "Choose a year from 2020 to 2026.")

    it "has nothing dated after the day it is for the person who asks" $ \world -> do
      company <- newCompany world "CashBasis"
      writeIORef world.clock (UTCTime (fromGregorian 2026 1 6) (hours 1)) -- Still the 5th in America, and the 6th in Europe.
      let latestAfter on = do
            post world ("/companies/" <> shown company <> "/sample-years") (sampleOf on 2026 100)
              `shouldReturn` (201, object ["added" .= (100 :: Int)])
            (_, list) <- get world ("/companies/" <> shown company <> "/invoices")
            pure (maximum (map (at ["summary", "issuedOn"]) (items list)))
      latestAfter "2026-01-05" `shouldReturn` "2026-01-05"
      latestAfter "2026-01-06" `shouldReturn` "2026-01-06"

    it "is refused on a day that has not begun anywhere" $ \world -> do
      company <- newCompany world "CashBasis"
      post world ("/companies/" <> shown company <> "/sample-years") (sampleOf "2027-01-01" 2026 40)
        `shouldReturn` (422, refused "2027-01-01 is in the future.")

  describe "the demo companies" $ do
    it "have nothing dated after the day it still is somewhere on earth" $ \world -> do
      writeIORef world.clock (UTCTime (fromGregorian 2026 1 6) (hours 1))
      addDemo world.env
      (_, body) <- get world "/companies"
      dates <- concat <$> mapM (\c -> map (at ["summary", "issuedOn"]) . items . snd <$> get world ("/companies/" <> shown (at ["id"] c) <> "/invoices")) (items body)
      maximum dates `shouldBe` "2026-01-05"

    it "are added to an empty database, and only then" $ \world -> do
      addDemo world.env
      addDemo world.env
      (_, body) <- get world "/companies"
      map (at ["company", "name"]) (items body) 
        `shouldBe` ["Fernhill Design", "Plainsail Software", "Quickstep Systems", "Tamarack Software"]
      map (at ["currency"]) (items body) `shouldBe` ["USD", "USD", "USD", "CAD"]
      (_, rows) <- get world ("/companies/" <> shown (at ["id"] (items body !! 2)) <> "/overview")
      [at ["decision", "method", "type"] y | y <- items rows, at ["year"] y `elem` [Number 2024, Number 2025]]
        `shouldBe` ["Cash", "Accrual"]

  describe "problems" $ do
    it "say what is wrong with a request that breaks a rule" $ \world -> do
      company <- newCompany world "CashBasis"
      invoice <- newInvoice world company "2025-01-05" (work "2025-01-05" 123450)
      void (issue world invoice 1 "2025-01-05")
      pay world invoice 2 "2025-01-20" 200000
        `shouldReturn` (422, refused "Only 1,234.50 is left to settle on this invoice.")
      pay world invoice 2 "2027-01-01" 100
        `shouldReturn` (422, refused "2027-01-01 is in the future.")
      let refusedDraft content = newRequestId world >>= \requestId -> create world company requestId "2025-01-05" content
      refusedDraft (workOver "CA" "2025-01-01" "120266-12-31" 1000)
        `shouldReturn` (422, refused "Work and payment have to be over by 2036-12-31.")
      refusedDraft (work "2025-01-05" 1000000000001)
        `shouldReturn` (422, refused "An invoice can come to at most 10,000,000,000.00 without tax.")

    it "accept the day it already is somewhere on earth, and no later one" $ \world -> do
      company <- newCompany world "CashBasis"
      writeIORef world.clock (UTCTime (fromGregorian 2026 12 31) (hours 11.5)) -- Half an hour into the new year in Auckland.
      let status on = newRequestId world >>= \requestId -> fst <$> create world company requestId on (work "2025-01-05" 1000)
      mapM status ["2027-01-01", "2027-01-02"] `shouldReturn` [201, 422]

    it "call an invoice overdue once the day it was due is over everywhere" $ \world -> do
      company <- newCompany world "CashBasis"
      invoice <- newInvoice world company "2026-12-01" (work "2026-12-01" 1000)
      void (issue world invoice 1 "2026-12-01")
      let statusAt time = do
            writeIORef world.clock time
            at ["summary", "status"] . snd <$> get world ("/invoices/" <> shown invoice)
      statusAt (UTCTime (fromGregorian 2027 1 1) (hours 2.5)) `shouldReturn` "Unpaid" -- December 31 in Vancouver.
      statusAt (UTCTime (fromGregorian 2027 1 1) (hours 12)) `shouldReturn` "Overdue"

    it "say when something does not exist" $ \world -> do
      (status, body) <- get world "/invoices/999"
      (status, at ["kind"] body) `shouldBe` (404, "NotFound")
      map fst <$> mapM (get world) ["/companies/999/invoices", "/companies/999/overview", "/companies/999/reports/2025", "/nowhere"]
        `shouldReturn` [404, 404, 404, 404]

    it "have the same shape when the request cannot be read" $ \world -> do
      (status, body) <- post world "/companies" (object ["name" .= ("x" :: Text)])
      (status, at ["kind"] body) `shouldBe` (400, "Unreadable")
      company <- newCompany world "CashBasis"
      (reportStatus, report) <- get world ("/companies/" <> shown company <> "/reports/2025?asIfAlways=barter")
      (reportStatus, at ["kind"] report) `shouldBe` (400, "Unreadable")

    it "have the same shape when the request does not fit the address" $ \world -> do
      let refusal method headers =
            answer world (srequest (SRequest (setPath defaultRequest {requestMethod = method, requestHeaders = headers} (url "/companies")) "{}"))
          unreadable status message = (status, object ["kind" .= ("Unreadable" :: Text), "message" .= (message :: Text)])
      refusal "DELETE" [] `shouldReturn` unreadable 405 "This address cannot be used with DELETE."
      refusal "POST" [("Content-Type", "text/plain")] `shouldReturn` unreadable 415 "Requests have to be JSON, with the content type application/json."
      refusal "GET" [("Accept", "text/html")] `shouldReturn` unreadable 406 "Answers are always application/json."

    it "refuse a character that cannot be stored, wherever it is" $ \world -> do
      company <- newCompany world "CashBasis"
      invoice <- newInvoice world company "2025-01-05" (work "2025-01-05" 100000)
      void (issue world invoice 1 "2025-01-05")
      let named name = object ["name" .= (name :: Text), "region" .= ("CA" :: Text)]
          withCustomer name = case work "2025-01-05" 100000 of
            Object content -> Object (KeyMap.insert "customer" (named name) content)
            other -> other
          unreadable = (400, object ["kind" .= ("Unreadable" :: Text), "message" .= ("Text cannot contain the null character (U+0000)." :: Text)])
      requestId <- newRequestId world
      create world company requestId "2025-01-05" (withCustomer "Ac\0me") `shouldReturn` unreadable
      change world invoice "void" 2 "2025-01-08" ["reason" .= ("\0" :: Text)] `shouldReturn` unreadable
      -- These characters look like it when they are written down.
      saveContent world invoice 2 "2025-01-08" (withCustomer "\\u0000 \t é 🎉") >>= (`shouldBe` 200) . fst

    it "refuse more than a megabyte before reading it" $ \world -> do
      let sized path headers bytes =
            answer world . srequest $
              SRequest
                (setPath defaultRequest {requestMethod = methodPost, requestHeaders = headers, requestBodyLength = KnownLength (fromIntegral (Lazy.length bytes))} (url path))
                bytes
          json = [("Content-Type", "application/json")]
      sized "/companies" json (encode (Text.replicate 1100000 "x"))
        `shouldReturn` (413, object ["kind" .= ("Unreadable" :: Text), "message" .= ("A request can have at most 1 MB." :: Text)])
      fst <$> sized "/companies" json (encode (companyWith "CashBasis" 2020)) `shouldReturn` 201

  describe "reports" $ do
    it "follow the company's method, and compare with the other one" $ \world -> do
      company <- newCompany world "CashBasis"
      invoice <- newInvoice world company "2024-12-20" (work "2024-12-15" 100000)
      void (issue world invoice 1 "2024-12-20")
      void (pay world invoice 2 "2025-02-10" 100000)
      let recognized year options = at ["totals", "fromInvoices"] . snd <$> get world ("/companies/" <> shown company <> "/reports/" <> year <> options)
      mapM (`recognized` "") ["2024", "2025"] `shouldReturn` [Number 0, Number 100000]
      mapM (`recognized` "?asIfAlways=accrual") ["2024", "2025"] `shouldReturn` [Number 100000, Number 0]

    it "can be seen as they stood before a payment was entered" $ \world -> do
      company <- newCompany world "CashBasis"
      invoice <- newInvoice world company "2025-01-05" (work "2025-01-05" 100000)
      void (issue world invoice 1 "2025-01-05")
      writeIORef world.clock (morningOf 2027 1 1)
      void (pay world invoice 2 "2025-02-10" 100000)
      let recognized options = at ["totals", "fromInvoices"] . snd <$> get world ("/companies/" <> shown company <> "/reports/2025" <> options)
      recognized "" `shouldReturn` Number 100000
      recognized "?asOf=2026-12-31T23:00:00Z" `shouldReturn` Number 0
      get world ("/companies/" <> shown company <> "/reports/2025?asOf=2024-12-31T23:00:00Z")
        `shouldReturn` (422, refused "2025 had not started yet on that day.")

    it "come as an overview from the first year to the last year with rules" $ \world -> do
      company <- newCompany world "CashBasis"
      (_, body) <- get world ("/companies/" <> shown company <> "/overview")
      map (at ["year"]) (items body) `shouldBe` map toJSON [2020 .. 2027 :: Int]

  it "shows which invoices a sales tax rule was used on" $ \world -> do
    company <- newCompany world "CashBasis"
    invoice <- newInvoice world company "2025-11-01" (workIn "WA" "2025-11-01" 100000)
    void (issue world invoice 1 "2025-11-01")
    (_, body) <- get world ("/companies/" <> shown company <> "/sales-tax/2025")
    [(at ["rule", "regionName"] u, at ["tax"] u, map (at ["invoiceId"]) (items (at ["lineItems"] u))) | u <- items body, at ["lineItems"] u /= toJSON ([] :: [Int])]
      `shouldBe` [("Washington", Number 6500, [invoice])]
    fst <$> get world ("/companies/" <> shown company <> "/sales-tax/2035") `shouldReturn` 422

  it "shows the rule book" $ \world -> do
    (_, body) <- get world "/rules/US"
    map (at ["year"]) (items body) `shouldBe` map toJSON [2019 .. 2027 :: Int]

withWorld :: String -> RuleBook -> (World -> IO ()) -> IO ()
withWorld server ruleBook run = do
  name <- (\t -> "revenue_booking_test_" <> filter (`elem` ['0' .. '9']) (show (diffUTCTime t (UTCTime (ModifiedJulianDay 0) 0)))) <$> getCurrentTime
  let onServer statement = bracket (connectPostgreSQL (Bytes.pack server)) close (\db -> void (execute_ db (fromString statement)))
      connectToTest = connectPostgreSQL (databaseUrl name)
  bracket_ (onServer ("create database " <> name)) (onServer ("drop database " <> name <> " with (force)")) $ do
    clock <- newIORef (morningOf 2026 12 31)
    bracket (newPool (defaultPoolConfig connectToTest close 30 8)) destroyAllResources $ \pool -> do
      withResource pool (`migrate` "db")
      run World {env = Env {pool, ruleBook, now = readIORef clock}, clock}
 where
  -- The same server, another database.
  databaseUrl name = Bytes.pack (reverse (drop 1 (dropWhile (/= '/') (reverse server))) <> "/" <> name)

morningOf :: Integer -> Int -> Int -> UTCTime
morningOf y m d = UTCTime (fromGregorian y m d) (hours 9)

hours :: Rational -> DiffTime
hours = fromRational . (* 3600)

-- Requests

get :: World -> Text -> IO (Int, Value)
get world path = answer world (request (setPath defaultRequest (url path)))

post :: World -> Text -> Value -> IO (Int, Value)
post = sendTo methodPost

sendTo :: Method -> World -> Text -> Value -> IO (Int, Value)
sendTo method world path body =
  answer world . srequest $
    SRequest (setPath defaultRequest {requestMethod = method, requestHeaders = [("Content-Type", "application/json")]} (url path)) (encode body)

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
newInvoice world company on content = do
  requestId <- newRequestId world
  at ["id"] . snd <$> create world company requestId on content

-- | Ask for a new invoice. Requests with the same id are the same request.
create :: World -> Value -> Text -> Text -> Value -> IO (Int, Value)
create world company requestId on content =
  post world ("/companies/" <> shown company <> "/invoices") (object ["requestId" .= requestId, "on" .= on, "content" .= content])

newRequestId :: World -> IO Text
newRequestId world = withResource world.env.pool $ \db -> do
  names <- query_ db "select gen_random_uuid()::text"
  case names of
    [Only name] -> pure name
    _ -> fail "expected one name"

numberOfInvoices :: World -> Value -> IO Int
numberOfInvoices world company = length . items . snd <$> get world ("/companies/" <> shown company <> "/invoices")

saveContent :: World -> Value -> Int -> Text -> Value -> IO (Int, Value)
saveContent world invoice version on content =
  sendTo methodPut world ("/invoices/" <> shown invoice <> "/content") (object ["version" .= version, "on" .= on, "content" .= content])

issue :: World -> Value -> Int -> Text -> IO (Int, Value)
issue world invoice version on = change world invoice "issue" version on []

pay :: World -> Value -> Int -> Text -> Int -> IO (Int, Value)
pay world invoice version on amount = change world invoice "payments" version on ["amount" .= amount]

change :: World -> Value -> Text -> Int -> Text -> [Pair] -> IO (Int, Value)
change world invoice what version on more =
  post world ("/invoices/" <> shown invoice <> "/" <> what) (object (["version" .= version, "on" .= on] <> more))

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
    , "prepayments" .= ("Defer" :: Text)
    ]

-- | One day of work in California, which does not tax it.
work :: Text -> Int -> Value
work = workIn "CA"

workIn :: Text -> Text -> Int -> Value
workIn region on = workOver region on on

workOver :: Text -> Text -> Text -> Int -> Value
workOver region from to price =
  object
    [ "customer" .= object ["name" .= ("Acme" :: Text), "region" .= region]
    , "work" .= object ["from" .= from, "to" .= to]
    , "lines" .= [object ["description" .= ("Work" :: Text), "category" .= ("itServices" :: Text), "net" .= price]]
    , "paymentDays" .= (30 :: Int)
    ]

sampleOf :: Text -> Int -> Int -> Value
sampleOf on year invoices =
  object
    [ "on" .= on
    , "plan"
        .= object
          [ "year" .= year
          , "business" .= ("ProjectsAndSubscriptions" :: Text)
          , "netTotal" .= (50000000 :: Int)
          , "invoices" .= invoices
          , "seed" .= (7 :: Int)
          ]
    ]

numbered :: Int -> Int -> Value
numbered year n = String (shown year <> "-" <> Text.justifyRight 4 '0' (shown n))

refused :: Text -> Value
refused message = object ["kind" .= ("Refused" :: Text), "message" .= message]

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
