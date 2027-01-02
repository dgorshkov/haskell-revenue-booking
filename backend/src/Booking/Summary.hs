-- | An invoice in one row, for lists.
module Booking.Summary
  ( Summary (..)
  , Status (..)
  , summarize
  ) where

import Booking.Invoice hiding (Invoice (..), dueOn, grossTotal, netTotal, outstanding, salesTaxTotal)
import Booking.Invoice qualified as Invoice
import Booking.Json
import Booking.Money
import Data.Aeson (ToJSON)
import Data.Maybe (isJust)
import Data.Text (Text)
import Data.Time (Day)
import GHC.Generics (Generic)

data Summary = Summary
  { status :: Status
  , number :: Maybe InvoiceNumber
  , customer :: Text
  , issuedOn :: Maybe Day
  , dueOn :: Maybe Day
  , netTotal :: Money
  , salesTaxTotal :: Maybe Money
  -- ^ Tax is added when the invoice is issued. Until then, this and the next two are unknown.
  , grossTotal :: Maybe Money
  , outstanding :: Maybe Money
  , hasPendingEdit :: Bool
  -- ^ Edited, but not reissued yet.
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain Summary

data Status = Draft | Unpaid | PartlySettled | Overdue | Settled | Void
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain Status

-- | Whether an invoice is overdue depends on today's date.
summarize :: Day -> Invoice.Invoice -> Summary
summarize today = \case
  Invoice.Draft (Dated _ content) ->
    Summary
      { status = Draft
      , number = Nothing
      , customer = content.customer.name
      , issuedOn = Nothing
      , dueOn = Nothing
      , netTotal = lineItemsTotal content
      , salesTaxTotal = Nothing
      , grossTotal = Nothing
      , outstanding = Nothing
      , hasPendingEdit = False
      }
  Invoice.Issued invoice -> row (statusOf invoice) (Invoice.outstanding invoice) invoice
  Invoice.Void invoice -> row Void mempty invoice
 where
  row status outstanding invoice =
    Summary
      { status
      , number = Just invoice.number
      , customer = invoice.content.customer.name
      , issuedOn = Just invoice.issuedOn
      , dueOn = Just (dueDate invoice)
      , netTotal = Invoice.netTotal invoice
      , salesTaxTotal = Just (Invoice.salesTaxTotal invoice)
      , grossTotal = Just (Invoice.grossTotal invoice)
      , outstanding = Just outstanding
      , hasPendingEdit = isJust invoice.pendingEdit
      }

  statusOf invoice
    | Invoice.outstanding invoice == mempty = Settled
    | dueDate invoice < today = Overdue
    | paidOrCredited invoice > mempty = PartlySettled
    | otherwise = Unpaid
