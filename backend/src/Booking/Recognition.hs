-- | When the price of one invoice counts as income.
--
-- Everything here follows from one question: how much of this invoice has been
-- counted by the end of a given day? 'countedBy' answers it, and 'bookings' lists
-- the days on which the answer changes.
module Booking.Recognition
  ( Method (..)
  , Prepayments (..)
  , Booking (..)
  , Cause (..)
  , countedBy
  , bookings
  , priceAfterCredits
  ) where

import Booking.Invoice
import Booking.Json
import Booking.Money
import Data.Aeson (FromJSON, ToJSON)
import Data.Time (Day)
import GHC.Generics (Generic)

data Method
  = -- | Income counts when the money arrives.
    Cash
  | -- | Income counts at the earliest of the work being done, the payment falling
    -- due and the payment arriving.
    Accrual Prepayments
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Tagged Method

-- | What an accrual company does with money that arrives, or falls due, before
-- the work is done.
data Prepayments
  = IncludeOnReceipt
  | -- | Count what has been earned, and the rest by the end of the next year.
    DeferToNextYear
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Plain Prepayments

data Booking = Booking
  { on :: Day
  , amount :: Money
  , cause :: Cause
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain Booking

data Cause = PaymentArrived | PaymentFellDue | WorkDone | DeferralEnded | CreditGiven
  deriving stock (Eq, Ord, Show, Generic)
  deriving (ToJSON) via Plain Cause

-- | The price without tax, less credits given up to and including this day.
priceAfterCredits :: LiveInvoice -> Day -> Money
priceAfterCredits = error "not written yet"

-- | How much of the price counts as income by the end of this day.
countedBy :: Method -> LiveInvoice -> Day -> Money
countedBy = error "not written yet"

-- | Every day on which income is booked, in order.
bookings :: Method -> LiveInvoice -> [Booking]
bookings = error "not written yet"
