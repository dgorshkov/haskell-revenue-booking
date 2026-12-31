-- | An invoice in one row, for lists.
module Booking.Summary
  ( Summary (..)
  , Status (..)
  , summarise
  ) where

import Booking.Invoice hiding (dueOn, gross, net, outstanding, tax)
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
summarise :: Day -> Invoice -> Summary
summarise today = \case
  Draft (Dated _ terms) ->
    Summary
      { status = NotSent
      , number = Nothing
      , customer = terms.customer.name
      , issuedOn = Nothing
      , dueOn = Nothing
      , net = netTotal terms
      , tax = mempty
      , gross = netTotal terms
      , outstanding = netTotal terms
      , editWaiting = False
      }
  Live invoice -> issued (liveStatus invoice) (Invoice.outstanding invoice) invoice
  Void invoice -> issued Cancelled mempty invoice
 where
  issued status outstanding invoice =
    Summary
      { status
      , number = Just invoice.number
      , customer = invoice.terms.customer.name
      , issuedOn = Just invoice.issuedOn
      , dueOn = Just (due invoice)
      , net = Invoice.net invoice
      , tax = Invoice.tax invoice
      , gross = Invoice.gross invoice
      , outstanding
      , editWaiting = isJust invoice.pendingEdit
      }

  liveStatus invoice
    | Invoice.outstanding invoice == mempty = Settled
    | due invoice < today = Overdue
    | settled invoice > mempty = PartlyPaid
    | otherwise = Unpaid

  due invoice = Invoice.dueOn invoice.issuedOn invoice.terms
