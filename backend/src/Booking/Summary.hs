-- | An invoice in one row, for lists.
module Booking.Summary
  ( Summary (..)
  , Status (..)
  , summarize
  ) where

import Booking.Invoice hiding (dueOn, outstanding)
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
  , net :: Money
  , tax :: Money
  , gross :: Money
  , outstanding :: Money
  , editWaiting :: Bool
  -- ^ Edited, but not reissued yet.
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain Summary

data Status = NotSent | Unpaid | PartlyPaid | Overdue | Settled | Cancelled
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain Status

-- | Whether an invoice is overdue depends on today's date.
summarize :: Day -> Invoice -> Summary
summarize today = \case
  Draft (Dated _ terms) ->
    Summary
      { status = NotSent
      , number = Nothing
      , customer = terms.customer.name
      , issuedOn = Nothing
      , dueOn = Nothing
      , net = lineItemsTotal terms
      , tax = mempty
      , gross = lineItemsTotal terms
      , outstanding = lineItemsTotal terms
      , editWaiting = False
      }
  Issued invoice -> issued (statusOf invoice) (Invoice.outstanding invoice) invoice
  Void invoice -> issued Cancelled mempty invoice
 where
  issued status outstanding invoice =
    Summary
      { status
      , number = Just invoice.number
      , customer = invoice.terms.customer.name
      , issuedOn = Just invoice.issuedOn
      , dueOn = Just (dueDate invoice)
      , net = netTotal invoice
      , tax = salesTaxTotal invoice
      , gross = grossTotal invoice
      , outstanding
      , editWaiting = isJust invoice.pendingEdit
      }

  statusOf invoice
    | Invoice.outstanding invoice == mempty = Settled
    | dueDate invoice < today = Overdue
    | paidOrCredited invoice > mempty = PartlyPaid
    | otherwise = Unpaid
