-- | Companies and events in Postgres.
module App.Store
  ( CompanyId (..)
  , withDatabase
  , migrate
  , addCompany
  , allCompanies
  , findCompany
  , lockCompany
  , addInvoice
  , findInvoiceByRequest
  , findHistory
  , companyHistories
  , appendEvent
  , addHistories
  , countIssued
  ) where

import Booking.Company
import Booking.Invoice
import Booking.Invoice.Event (RecordedEvent (..))
import Control.Exception (Exception, catch, throwIO, try)
import Control.Monad (unless, void)
import Data.Aeson (FromJSON, ToJSON)
import Data.Foldable (for_)
import Data.List (sort)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Maybe (listToMaybe)
import Data.Pool (Pool, withResource)
import Data.String (fromString)
import Data.Text (Text)
import Data.Time.Calendar (Year)
import Data.UUID.Types (UUID)
import Database.PostgreSQL.Simple
import Database.PostgreSQL.Simple.Newtypes (Aeson (..))
import System.Directory (listDirectory)
import System.FilePath (takeExtension, (</>))
import Web.HttpApiData (FromHttpApiData)

newtype CompanyId = CompanyId Int
  deriving stock (Show)
  deriving newtype (Eq, Ord, ToJSON, FromJSON, FromHttpApiData)

-- | Use a connection from the pool. One that has died in the meantime, for example
-- because the database restarted, is thrown away and the next one is tried.
withDatabase :: Pool Connection -> (Connection -> IO a) -> IO a
withDatabase pool action = do
  result <- try . withResource pool $ \db -> do
    alive <- isAlive db
    unless alive (throwIO Died)
    action db
  either (\Died -> withDatabase pool action) pure result
 where
  isAlive db = (True <$ (query_ db "select 1" :: IO [Only Int])) `catch` \(_ :: SqlError) -> pure False

data Died = Died
  deriving stock (Show)

instance Exception Died

-- | Run the files in this folder that have not been run yet, in order of name.
migrate :: Connection -> FilePath -> IO ()
migrate db folder = do
  files <- sort . filter ((== ".sql") . takeExtension) <$> listDirectory folder
  withTransaction db $ do
    -- Two servers starting together take turns.
    _ <- query_ db "select pg_advisory_xact_lock(4481)::text" :: IO [Only Text]
    -- Postgres would remark on every start that the table is there already.
    _ <- execute_ db "set local client_min_messages to warning"
    _ <- execute_ db "create table if not exists migrations (name text primary key)"
    done <- map fromOnly <$> query_ db "select name from migrations"
    for_ (filter (`notElem` done) files) $ \file -> do
      statements <- readFile (folder </> file)
      _ <- execute_ db (fromString statements)
      execute db "insert into migrations (name) values (?)" (Only file)

addCompany :: Connection -> Company -> IO CompanyId
addCompany db company =
  CompanyId <$> (onlyValue =<< query db "insert into companies (details) values (?) returning id" (Only (Aeson company)))

allCompanies :: Connection -> IO [(CompanyId, Company)]
allCompanies db = do
  rows <- query_ db "select id, details from companies order by id"
  pure [(CompanyId company, details) | (company, Aeson details) <- rows]

findCompany :: Connection -> CompanyId -> IO (Maybe Company)
findCompany db (CompanyId company) = do
  rows <- query db "select details from companies where id = ?" (Only company)
  pure (listToMaybe [details | Only (Aeson details) <- rows])

-- | Make other requests for this company wait until this transaction ends.
lockCompany :: Connection -> CompanyId -> IO ()
lockCompany db (CompanyId company) =
  void (query db "select id from companies where id = ? for no key update" (Only company) :: IO [Only Int])

-- | Add an invoice without events, and remember which request it was for.
addInvoice :: Connection -> CompanyId -> UUID -> IO InvoiceId
addInvoice db (CompanyId company) request =
  InvoiceId <$> (onlyValue =<< query db "insert into invoices (company_id, request) values (?, ?) returning id" (company, request))

-- | The invoice that this request has already added.
findInvoiceByRequest :: Connection -> CompanyId -> UUID -> IO (Maybe InvoiceId)
findInvoiceByRequest db (CompanyId company) request = do
  rows <- query db "select id from invoices where company_id = ? and request = ?" (company, request)
  pure (listToMaybe [InvoiceId invoice | Only invoice <- rows])

-- | The company an invoice belongs to, and its events, oldest first.
findHistory :: Connection -> InvoiceId -> IO (Maybe (CompanyId, [RecordedEvent]))
findHistory db (InvoiceId invoice) = do
  owners <- query db "select company_id from invoices where id = ?" (Only invoice)
  rows <- query db "select applies_on, recorded_at, event from events where invoice_id = ? order by sequence" (Only invoice)
  pure $ case owners of
    [Only company] -> Just (CompanyId company, [RecordedEvent on at event | (on, at, Aeson event) <- rows])
    _ -> Nothing

companyHistories :: Connection -> CompanyId -> IO (Map InvoiceId [RecordedEvent])
companyHistories db (CompanyId company) = do
  rows <-
    query
      db
      "select invoice_id, applies_on, recorded_at, event \
      \from events join invoices on invoices.id = invoice_id \
      \where company_id = ? order by invoice_id, sequence"
      (Only company)
  pure $ Map.fromAscListWith (flip (<>)) [(InvoiceId invoice, [RecordedEvent on at event]) | (invoice, on, at, Aeson event) <- rows]

-- | Add an event at this position in an invoice's history.
appendEvent :: Connection -> InvoiceId -> Int -> RecordedEvent -> IO ()
appendEvent db (InvoiceId invoice) position new =
  void $
    execute
      db
      "insert into events (invoice_id, sequence, applies_on, recorded_at, event) values (?, ?, ?, ?, ?)"
      (invoice, position, new.on, new.recordedAt, Aeson new.event)

-- | Add many new invoices with their events at once.
addHistories :: Connection -> CompanyId -> [[RecordedEvent]] -> IO ()
addHistories db (CompanyId company) histories = do
  ids <- query db "insert into invoices (company_id) select ? from generate_series(1, ?) returning id" (company, length histories)
  void $
    executeMany
      db
      "insert into events (invoice_id, sequence, applies_on, recorded_at, event) values (?, ?, ?, ?, ?)"
      [ (invoice :: Int, position, new.on, new.recordedAt, Aeson new.event)
      | (Only invoice, history) <- zip ids histories
      , (position, new) <- zip [1 :: Int ..] history
      ]

-- | How many invoices the company has issued in this year. Events are never
-- removed, so this is also the last invoice number used.
--
-- The name of the event is as in @test/stored-events.json@.
countIssued :: Connection -> CompanyId -> Year -> IO Int
countIssued db (CompanyId company) year =
  onlyValue
    =<< query
      db
      "select count(*) from events join invoices on invoices.id = invoice_id \
      \where company_id = ? and event ->> 'type' = 'Issued' and extract(year from applies_on) = ?"
      (company, year)

onlyValue :: [Only a] -> IO a
onlyValue = \case
  [Only value] -> pure value
  rows -> fail ("expected one row, got " <> show (length rows))
