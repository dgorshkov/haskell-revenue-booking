{-# LANGUAGE TypeOperators #-}

-- | The HTTP API: what can be asked, and how each request is answered.
module App.Api
  ( Api (..)
  , Env (..)
  , application

    -- * What is sent and received
  , CompanyEntry (..)
  , NewInvoice (..)
  , InvoiceRequest (..)
  , InvoiceEntry (..)
  , InvoiceDetail (..)
  ) where

import App.Problem
import App.Store
import Booking.Company
import Booking.Invoice
import Booking.Json
import Booking.Report
import Booking.Rules
import Booking.Summary
import Data.Aeson (FromJSON, ToJSON)
import Data.Pool (Pool)
import Data.Time (Day, UTCTime)
import Data.Time.Calendar (Year)
import Database.PostgreSQL.Simple (Connection)
import GHC.Generics (Generic)
import Servant hiding (Summary)

data Api mode = Api
  { companies :: mode :- "companies" :> Get '[JSON] [CompanyEntry]
  , createCompany :: mode :- "companies" :> ReqBody '[JSON] Company :> PostCreated '[JSON] CompanyEntry
  , invoices :: mode :- "companies" :> Capture "company" CompanyId :> "invoices" :> Get '[JSON] [InvoiceEntry]
  , createInvoice ::
      mode
        :- "companies"
          :> Capture "company" CompanyId
          :> "invoices"
          :> ReqBody '[JSON] NewInvoice
          :> PostCreated '[JSON] InvoiceDetail
  , report ::
      mode
        :- "companies"
          :> Capture "company" CompanyId
          :> "reports"
          :> Capture "year" Year
          :> QueryParam "asOf" UTCTime
          :> QueryParam "asIfAlways" Basis
          :> Get '[JSON] Report
  , overview ::
      mode
        :- "companies"
          :> Capture "company" CompanyId
          :> "overview"
          :> QueryParam "asIfAlways" Basis
          :> Get '[JSON] [YearInShort]
  , invoice :: mode :- "invoices" :> Capture "invoice" InvoiceId :> Get '[JSON] InvoiceDetail
  , command ::
      mode
        :- "invoices"
          :> Capture "invoice" InvoiceId
          :> "commands"
          :> ReqBody '[JSON] InvoiceRequest
          :> Post '[JSON] InvoiceDetail
  , rules :: mode :- "rules" :> Capture "jurisdiction" Jurisdiction :> Get '[JSON] [RuleSet]
  }
  deriving stock (Generic)

data CompanyEntry = CompanyEntry {id :: CompanyId, company :: Company}
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain CompanyEntry

data NewInvoice = NewInvoice {on :: Day, terms :: Terms}
  deriving stock (Eq, Show, Generic)
  deriving (FromJSON) via Plain NewInvoice

-- | Something to do to an invoice. The client says how many events it has seen, so
-- a request based on an old state is refused.
data InvoiceRequest = InvoiceRequest
  { on :: Day
  , eventsSeen :: Int
  , command :: Command
  }
  deriving stock (Eq, Show, Generic)
  deriving (FromJSON) via Plain InvoiceRequest

data InvoiceEntry = InvoiceEntry {id :: InvoiceId, summary :: Summary}
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain InvoiceEntry

data InvoiceDetail = InvoiceDetail
  { id :: InvoiceId
  , company :: CompanyId
  , summary :: Summary
  , terms :: Terms
  , pendingEdit :: Maybe Terms
  , taxes :: [LineTax]
  , history :: [Recorded]
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain InvoiceDetail

data Env = Env
  { pool :: Pool Connection
  , book :: RuleBook
  , now :: IO UTCTime
  }

application :: Env -> Application
application = error "not written yet"
