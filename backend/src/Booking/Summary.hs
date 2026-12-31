-- | An invoice in one row, for lists.
module Booking.Summary
  ( Summary (..)
  , Status (..)
  , summarise
  ) where

import Booking.Invoice
import Booking.Json
import Booking.Money
import Data.Aeson (ToJSON)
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
summarise = error "not written yet"
