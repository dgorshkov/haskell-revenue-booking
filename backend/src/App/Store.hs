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
  pure [(CompanyId companyId, details) | (companyId, Aeson details) <- rows]

findCompany :: Connection -> CompanyId -> IO (Maybe Company)
findCompany db (CompanyId companyId) = do
  rows <- query db "select details from companies where id = ?" (Only companyId)
  pure (listToMaybe [details | Only (Aeson details) <- rows])

-- | Make other requests for this company wait until this transaction ends.
lockCompany :: Connection -> CompanyId -> IO ()
lockCompany db (CompanyId companyId) =
  void (query db "select id from companies where id = ? for no key update" (Only companyId) :: IO [Only Int])

-- | Add an invoice without events, and remember which request it was for.
addInvoice :: Connection -> CompanyId -> UUID -> IO InvoiceId
addInvoice db (CompanyId companyId) requestId =
  InvoiceId <$> (onlyValue =<< query db "insert into invoices (company_id, request) values (?, ?) returning id" (companyId, requestId))

-- | The invoice that this request has already added.
findInvoiceByRequest :: Connection -> CompanyId -> UUID -> IO (Maybe InvoiceId)
findInvoiceByRequest db (CompanyId companyId) requestId = do
  rows <- query db "select id from invoices where company_id = ? and request = ?" (companyId, requestId)
  pure (listToMaybe [InvoiceId invoiceId | Only invoiceId <- rows])

-- | The company an invoice belongs to, and its events, oldest first.
findHistory :: Connection -> InvoiceId -> IO (Maybe (CompanyId, [RecordedEvent]))
findHistory db (InvoiceId invoiceId) = do
  owners <- query db "select company_id from invoices where id = ?" (Only invoiceId)
  rows <- query db "select applies_on, recorded_at, event from events where invoice_id = ? order by sequence" (Only invoiceId)
  pure $ case owners of
    [Only companyId] -> Just (CompanyId companyId, [RecordedEvent on at event | (on, at, Aeson event) <- rows])
    _ -> Nothing

companyHistories :: Connection -> CompanyId -> IO (Map InvoiceId [RecordedEvent])
companyHistories db (CompanyId companyId) = do
  rows <-
    query
      db
      "select invoice_id, applies_on, recorded_at, event \
      \from events join invoices on invoices.id = invoice_id \
      \where company_id = ? order by invoice_id, sequence"
      (Only companyId)
  pure $ Map.fromAscListWith (flip (<>)) [(InvoiceId invoiceId, [RecordedEvent on at event]) | (invoiceId, on, at, Aeson event) <- rows]

-- | Add an event at this position in an invoice's history.
appendEvent :: Connection -> InvoiceId -> Int -> RecordedEvent -> IO ()
appendEvent db (InvoiceId invoiceId) position recorded =
  void $
    execute
      db
      "insert into events (invoice_id, sequence, applies_on, recorded_at, event) values (?, ?, ?, ?, ?)"
      (invoiceId, position, recorded.on, recorded.recordedAt, Aeson recorded.event)

-- | Add many new invoices with their events at once.
addHistories :: Connection -> CompanyId -> [[RecordedEvent]] -> IO ()
addHistories db (CompanyId companyId) histories = do
  ids <- query db "insert into invoices (company_id) select ? from generate_series(1, ?) returning id" (companyId, length histories)
  void $
    executeMany
      db
      "insert into events (invoice_id, sequence, applies_on, recorded_at, event) values (?, ?, ?, ?, ?)"
      [ (invoiceId :: Int, position, recorded.on, recorded.recordedAt, Aeson recorded.event)
      | (Only invoiceId, history) <- zip ids histories
      , (position, recorded) <- zip [1 :: Int ..] history
      ]

-- | How many invoices the company has issued in this year. Events are never
-- removed, so this is also the last invoice number used.
--
-- The name of the event is as in @test/stored-events.json@.
countIssued :: Connection -> CompanyId -> Year -> IO Int
countIssued db (CompanyId companyId) year =
  onlyValue
    =<< query
      db
      "select count(*) from events join invoices on invoices.id = invoice_id \
      \where company_id = ? and event ->> 'type' = 'Issued' and extract(year from applies_on) = ?"
      (companyId, year)

onlyValue :: [Only a] -> IO a
onlyValue = \case
  [Only value] -> pure value
  rows -> fail ("expected one row, got " <> show (length rows))
