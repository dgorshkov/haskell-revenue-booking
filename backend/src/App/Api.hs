{-# LANGUAGE TypeOperators #-}

-- | The HTTP API: what can be asked, and what is sent and received.
module App.Api
  ( Api (..)
  , CompanyEntry (..)
  , NewInvoice (..)
  , DraftChange (..)
  , Issuing (..)
  , Discarding (..)
  , NewPayment (..)
  , NewSampleYear (..)
  , NewCredit (..)
  , Voiding (..)
  , Added (..)
  , InvoiceEntry (..)
  , InvoiceDetail (..)
  ) where

import App.StorableJson (StorableJson)
import App.Store (CompanyId)
import Booking.Activity (Activity, CreditNote, Payment)
import Booking.Company
import Booking.Invoice hiding (CreditNote)
import Booking.Invoice.Action
import Booking.Json
import Booking.Money (Money)
import Booking.RecognitionByYear (ByMethod)
import Booking.Report
import Booking.Rules
import Booking.SalesTaxByRule
import Booking.Samples
import Booking.Summary
import Data.Aeson (FromJSON, ToJSON)
import Data.Text (Text)
import Data.Time (Day, UTCTime)
import Data.Time.Calendar (Year)
import Data.UUID.Types (UUID)
import GHC.Generics (Generic)
import Servant hiding (Summary)

data Api mode = Api
  { companies :: mode :- "companies" :> Get '[JSON] [CompanyEntry]
  , createCompany :: mode :- "companies" :> ReqBody '[StorableJson] Company :> PostCreated '[JSON] CompanyEntry
  , invoices :: mode :- "companies" :> Capture "company" CompanyId :> "invoices" :> Get '[JSON] [InvoiceEntry]
  , createInvoice ::
      mode
        :- "companies"
          :> Capture "company" CompanyId
          :> "invoices"
          :> ReqBody '[StorableJson] NewInvoice
          :> PostCreated '[JSON] InvoiceDetail
  , addSampleYear ::
      mode
        :- "companies"
          :> Capture "company" CompanyId
          :> "sample-years"
          :> ReqBody '[StorableJson] NewSampleYear
          :> PostCreated '[JSON] Added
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
  , saveDraft :: mode :- ChangeInvoice "draft" DraftChange Put
  , issue :: mode :- ChangeInvoice "issue" Issuing Post
  , discard :: mode :- ChangeInvoice "discard" Discarding Post
  , pay :: mode :- ChangeInvoice "payments" NewPayment PostCreated
  , credit :: mode :- ChangeInvoice "credits" NewCredit PostCreated
  , void :: mode :- ChangeInvoice "void" Voiding Post
  , salesTax ::
      mode
        :- "companies"
          :> Capture "company" CompanyId
          :> "sales-tax"
          :> Capture "year" Year
          :> Get '[JSON] [RuleUse]
  , rules :: mode :- "rules" :> Capture "jurisdiction" Jurisdiction :> Get '[JSON] [RuleSet]
  }
  deriving stock (Generic)

-- | Every change to an invoice answers with the invoice as it is afterwards.
type ChangeInvoice path body verb =
  "invoices" :> Capture "invoice" InvoiceId :> path :> ReqBody '[StorableJson] body :> verb '[JSON] InvoiceDetail

data CompanyEntry = CompanyEntry
  { id :: CompanyId
  , company :: Company
  , currency :: Text
  -- ^ Of all its amounts.
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain CompanyEntry

-- | The client makes up the name of the request. When no answer arrives, it can send
-- the same request again without adding a second invoice.
data NewInvoice = NewInvoice {request :: UUID, on :: Day, terms :: Terms}
  deriving stock (Eq, Show, Generic)
  deriving (FromJSON) via Plain NewInvoice

-- Changes to an invoice. Each one names the version it is based on, and is refused
-- when somebody else has changed the invoice since.

-- | The next version to send: the draft itself, or a correction to an invoice that
-- the customer already has.
data DraftChange = DraftChange {version :: Int, on :: Day, terms :: Terms}
  deriving stock (Eq, Show, Generic)
  deriving (FromJSON) via Plain DraftChange

-- | Send the draft, for the first time or again.
data Issuing = Issuing {version :: Int, on :: Day}
  deriving stock (Eq, Show, Generic)
  deriving (FromJSON) via Plain Issuing

-- | Throw away a correction that was not sent. The customer keeps what they have.
data Discarding = Discarding {version :: Int, on :: Day}
  deriving stock (Eq, Show, Generic)
  deriving (FromJSON) via Plain Discarding

data NewPayment = NewPayment {version :: Int, on :: Day, amount :: Money}
  deriving stock (Eq, Show, Generic)
  deriving (FromJSON) via Plain NewPayment

data NewCredit = NewCredit {version :: Int, on :: Day, amount :: Money, reason :: Text}
  deriving stock (Eq, Show, Generic)
  deriving (FromJSON) via Plain NewCredit

data Voiding = Voiding {version :: Int, on :: Day, reason :: Text}
  deriving stock (Eq, Show, Generic)
  deriving (FromJSON) via Plain Voiding

data InvoiceEntry = InvoiceEntry {id :: InvoiceId, summary :: Summary}
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain InvoiceEntry

data InvoiceDetail = InvoiceDetail
  { id :: InvoiceId
  , company :: CompanyId
  , version :: Int
  , summary :: Summary
  , terms :: Terms
  -- ^ What the customer has, or the draft if nothing was sent yet.
  , draft :: Maybe Terms
  -- ^ A correction that has not been sent.
  , taxes :: [LineTaxes]
  -- ^ For each line, in the same order.
  , payments :: [Payment]
  , credits :: [CreditNote]
  , activity :: [Activity]
  , actions :: [Action]
  -- ^ What can be done with the invoice now.
  , counts :: Maybe ByMethod
  -- ^ In which years it counts. A draft or a void invoice counts in none.
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain InvoiceDetail

-- | The day it is for the person who asks, and what to invent up to that day.
data NewSampleYear = NewSampleYear {on :: Day, plan :: SampleYear}
  deriving stock (Eq, Show, Generic)
  deriving (FromJSON) via Plain NewSampleYear

-- | How many invoices were added.
newtype Added = Added {added :: Int}
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain Added
