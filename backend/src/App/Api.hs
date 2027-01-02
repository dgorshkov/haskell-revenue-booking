{-# LANGUAGE TypeOperators #-}

-- | The HTTP API: what can be asked, and what is sent and received.
module App.Api
  ( Api (..)
  , CompanyDetail (..)
  , CreateInvoiceRequest (..)
  , SaveContentRequest (..)
  , IssueRequest (..)
  , DiscardEditRequest (..)
  , RecordPaymentRequest (..)
  , SampleYearRequest (..)
  , IssueCreditNoteRequest (..)
  , VoidInvoiceRequest (..)
  , SampleYearResult (..)
  , InvoiceListItem (..)
  , InvoiceDetail (..)
  ) where

import App.StorableJson (StorableJson)
import App.Store (CompanyId)
import Booking.Activity (Activity, DatedCreditNote, DatedPayment)
import Booking.Company
import Booking.Invoice
import Booking.Invoice.Action (Action)
import Booking.Json
import Booking.Money (Money)
import Booking.RecognitionByYear (RecognitionByMethod)
import Booking.Report
import Booking.Rules
import Booking.SalesTaxByRule
import Booking.Samples
import Booking.Summary (Summary)
import Data.Aeson (FromJSON, ToJSON)
import Data.Text (Text)
import Data.Time (Day, UTCTime)
import Data.Time.Calendar (Year)
import Data.UUID.Types (UUID)
import GHC.Generics (Generic)
import Servant hiding (Summary)

data Api mode = Api
  { companies :: mode :- "companies" :> Get '[JSON] [CompanyDetail]
  , createCompany :: mode :- "companies" :> ReqBody '[StorableJson] Company :> PostCreated '[JSON] CompanyDetail
  , invoices :: mode :- "companies" :> Capture "company" CompanyId :> "invoices" :> Get '[JSON] [InvoiceListItem]
  , createInvoice ::
      mode
        :- "companies"
          :> Capture "company" CompanyId
          :> "invoices"
          :> ReqBody '[StorableJson] CreateInvoiceRequest
          :> PostCreated '[JSON] InvoiceDetail
  , addSampleYear ::
      mode
        :- "companies"
          :> Capture "company" CompanyId
          :> "sample-years"
          :> ReqBody '[StorableJson] SampleYearRequest
          :> PostCreated '[JSON] SampleYearResult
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
          :> Get '[JSON] [YearOverview]
  , invoice :: mode :- "invoices" :> Capture "invoice" InvoiceId :> Get '[JSON] InvoiceDetail
  , saveContent :: mode :- ChangeInvoice "content" SaveContentRequest Put
  , issue :: mode :- ChangeInvoice "issue" IssueRequest Post
  , discardEdit :: mode :- ChangeInvoice "discard-edit" DiscardEditRequest Post
  , recordPayment :: mode :- ChangeInvoice "payments" RecordPaymentRequest PostCreated
  , issueCreditNote :: mode :- ChangeInvoice "credit-notes" IssueCreditNoteRequest PostCreated
  , voidInvoice :: mode :- ChangeInvoice "void" VoidInvoiceRequest Post
  , salesTax ::
      mode
        :- "companies"
          :> Capture "company" CompanyId
          :> "sales-tax"
          :> Capture "year" Year
          :> Get '[JSON] [SalesTaxByRule]
  , rules :: mode :- "rules" :> Capture "jurisdiction" Jurisdiction :> Get '[JSON] [RuleSet]
  }
  deriving stock (Generic)

-- | Every change to an invoice answers with the invoice as it is afterwards.
type ChangeInvoice path body verb =
  "invoices" :> Capture "invoice" InvoiceId :> path :> ReqBody '[StorableJson] body :> verb '[JSON] InvoiceDetail

data CompanyDetail = CompanyDetail
  { id :: CompanyId
  , company :: Company
  , currency :: Text
  -- ^ Of all its amounts.
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain CompanyDetail

-- | The client makes up the id of the request. When no answer arrives, it can send
-- the same request again without adding a second invoice.
data CreateInvoiceRequest = CreateInvoiceRequest {requestId :: UUID, on :: Day, content :: InvoiceContent}
  deriving stock (Eq, Show, Generic)
  deriving (FromJSON) via Plain CreateInvoiceRequest

-- Changes to an invoice. Each one names the version it is based on, and is refused
-- when somebody else has changed the invoice since.

-- | The new content of a draft, or an edit to an invoice that the customer already has.
data SaveContentRequest = SaveContentRequest {version :: Int, on :: Day, content :: InvoiceContent}
  deriving stock (Eq, Show, Generic)
  deriving (FromJSON) via Plain SaveContentRequest

-- | Issue the draft, or reissue with the pending edit.
data IssueRequest = IssueRequest {version :: Int, on :: Day}
  deriving stock (Eq, Show, Generic)
  deriving (FromJSON) via Plain IssueRequest

-- | Drop the pending edit. The customer keeps what they have.
data DiscardEditRequest = DiscardEditRequest {version :: Int, on :: Day}
  deriving stock (Eq, Show, Generic)
  deriving (FromJSON) via Plain DiscardEditRequest

data RecordPaymentRequest = RecordPaymentRequest {version :: Int, on :: Day, amount :: Money}
  deriving stock (Eq, Show, Generic)
  deriving (FromJSON) via Plain RecordPaymentRequest

data IssueCreditNoteRequest = IssueCreditNoteRequest {version :: Int, on :: Day, amount :: Money, reason :: Text}
  deriving stock (Eq, Show, Generic)
  deriving (FromJSON) via Plain IssueCreditNoteRequest

data VoidInvoiceRequest = VoidInvoiceRequest {version :: Int, on :: Day, reason :: Text}
  deriving stock (Eq, Show, Generic)
  deriving (FromJSON) via Plain VoidInvoiceRequest

data InvoiceListItem = InvoiceListItem {id :: InvoiceId, summary :: Summary}
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain InvoiceListItem

data InvoiceDetail = InvoiceDetail
  { id :: InvoiceId
  , companyId :: CompanyId
  , version :: Int
  , summary :: Summary
  , content :: InvoiceContent
  -- ^ What the customer has, or the draft if it was never issued.
  , pendingEdit :: Maybe InvoiceContent
  , taxes :: [LineTaxes]
  -- ^ For each line item, in the same order.
  , payments :: [DatedPayment]
  , creditNotes :: [DatedCreditNote]
  , activity :: [Activity]
  , actions :: [Action]
  -- ^ What can be done with the invoice now.
  , recognition :: Maybe RecognitionByMethod
  -- ^ A draft or a void invoice has none.
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain InvoiceDetail

-- | The day it is for the person who asks, and what to invent up to that day.
data SampleYearRequest = SampleYearRequest {on :: Day, plan :: SampleYear}
  deriving stock (Eq, Show, Generic)
  deriving (FromJSON) via Plain SampleYearRequest

-- | How many invoices were added.
newtype SampleYearResult = SampleYearResult {added :: Int}
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain SampleYearResult
