-- | Companies and events in Postgres.
module App.Store
  ( CompanyId (..)
  , migrate
  , addCompany
  , allCompanies
  , findCompany
  , lockCompany
  , addInvoice
  , findHistory
  , companyHistories
  , append
  , issuedIn
  ) where

import Booking.Company
import Booking.Invoice
import Booking.Report (InvoiceId (..))
import Data.Aeson (FromJSON, ToJSON)
import Data.Map.Strict (Map)
import Data.Time.Calendar (Year)
import Database.PostgreSQL.Simple
import Web.HttpApiData (FromHttpApiData)

newtype CompanyId = CompanyId Int
  deriving stock (Show)
  deriving newtype (Eq, Ord, ToJSON, FromJSON, FromHttpApiData)

-- | Run the files in this folder that have not been run yet, in order of name.
migrate :: Connection -> FilePath -> IO ()
migrate = error "not written yet"

addCompany :: Connection -> Company -> IO CompanyId
addCompany = error "not written yet"

allCompanies :: Connection -> IO [(CompanyId, Company)]
allCompanies = error "not written yet"

findCompany :: Connection -> CompanyId -> IO (Maybe Company)
findCompany = error "not written yet"

-- | Make other requests for this company wait until this transaction ends.
lockCompany :: Connection -> CompanyId -> IO ()
lockCompany = error "not written yet"

addInvoice :: Connection -> CompanyId -> IO InvoiceId
addInvoice = error "not written yet"

-- | The company an invoice belongs to, and its events, oldest first.
findHistory :: Connection -> InvoiceId -> IO (Maybe (CompanyId, [Recorded]))
findHistory = error "not written yet"

companyHistories :: Connection -> CompanyId -> IO (Map InvoiceId [Recorded])
companyHistories = error "not written yet"

-- | Add an event at this position in an invoice's history.
append :: Connection -> InvoiceId -> Int -> Recorded -> IO ()
append = error "not written yet"

-- | How many invoices the company has issued in this year.
issuedIn :: Connection -> CompanyId -> Year -> IO Int
issuedIn = error "not written yet"
