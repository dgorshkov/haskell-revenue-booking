-- | When the price of one invoice counts as income.
--
-- Everything here follows from one question: how much of this invoice has been
-- counted by the end of a given day? 'countedBy' answers it, and 'bookings' lists
-- the days on which the answer changes.
module Booking.Recognition
  ( Method (..)
  , Timing (..)
  , Booking (..)
  , Cause (..)
  , countedBy
  , bookings
  ) where

import Booking.Calendar
import Booking.Invoice
import Booking.Json
import Booking.Money
import Booking.Rules (Deferral (..))
import Data.Aeson (FromJSON, ToJSON)
import Data.Set qualified as Set
import Data.Time (Day, addDays, diffDays)
import GHC.Generics (Generic)

data Method
  = -- | Income counts when the money arrives.
    Cash
  | -- | Income counts when the work is done, or when it is received before that.
    Accrual Timing
  deriving stock (Eq, Ord, Show, Generic)
  deriving (ToJSON, FromJSON) via Tagged Method

-- | What accrual does with money that is received before the work is done.
data Timing = Timing
  { dueCountsAsReceived :: Bool
  , deferral :: Deferral
  }
  deriving stock (Eq, Ord, Show, Generic)
  deriving (ToJSON, FromJSON) via Plain Timing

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

-- | How much of the price counts as income by the end of this day.
countedBy :: Method -> IssuedInvoice -> Day -> Money
countedBy method i d = case method of
  Cash
    -- Settled in full, all that is left counts. The share below can be a cent off when
    -- a credit splits at exactly half a cent, because both parts are rounded up.
    | paidThrough i d == grossTotal i `minus` creditedThrough i d -> netAfterCreditNotes i d
    | otherwise -> share (paidThrough i d `ratioOf` grossTotal i) (netTotal i)
  Accrual timing -> share (accruedShare timing i d) (netAfterCreditNotes i d)

-- | Every day on which income is booked, in order.
bookings :: Method -> IssuedInvoice -> [Booking]
bookings method i = filter ((/= mempty) . (.amount)) (concat (zipWith step (Nothing : map Just days) days))
 where
  days = Set.toAscList (Set.fromList (decisiveDays method i))

  -- Two things can happen on one day: more of the price is reached, and a credit
  -- lowers the price. They are booked apart, so that each has its own reason.
  step before d =
    [ Booking d (reached `minus` maybe mempty (countedBy method i) before) (causeOn d)
    , Booking d (countedBy method i d `minus` reached) CreditGiven
    ]
   where
    reached = countedBy method (withoutLaterCredits before) d

  withoutLaterCredits before = i {creditNotes = [c | c <- i.creditNotes, Just c.on <= before]}

  causeOn d = case method of
    Cash -> PaymentArrived
    Accrual timing
      | earnedShare i d >= accruedShare timing i d -> WorkDone
      | timing.deferral /= NoDeferral -> DeferralEnded
      | timing.dueCountsAsReceived && d == dueDate i -> PaymentFellDue
      | otherwise -> PaymentArrived

-- | The days on which the counted amount can change.
decisiveDays :: Method -> IssuedInvoice -> [Day]
decisiveDays method i = map (.on) i.payments <> map (.on) i.creditNotes <> accrualDays
 where
  accrualDays = case method of
    Cash -> []
    Accrual timing -> earningDays i.terms.work <> case timing.deferral of
      NoDeferral -> dueDays timing
      UntilEndOfNextYear -> [yearEnd (yearOf d + 1) | d <- dueDays timing <> map (.on) i.payments <> map (.on) i.creditNotes]
      UntilEarned -> []
  dueDays timing = [dueDate i | timing.dueCountsAsReceived]

-- | Under accrual: the share of the price that counts by the end of this day.
accruedShare :: Timing -> IssuedInvoice -> Day -> Rational
accruedShare timing i d = case timing.deferral of
  NoDeferral -> max (earnedShare i d) (receivedShare timing i d)
  -- What was received by the end of a year has to be counted by the end of the
  -- next one, whether or not it has been earned by then.
  UntilEndOfNextYear -> max (earnedShare i d) (receivedShare timing i (yearEnd (lastFullYear - 1)))
  UntilEarned -> earnedShare i d
 where
  lastFullYear = if d == yearEnd (yearOf d) then yearOf d else yearOf d - 1

-- | The share of the price received by the end of this day. Under some rules,
-- money that is due counts as received: the right to it is fixed.
receivedShare :: Timing -> IssuedInvoice -> Day -> Rational
receivedShare timing i d
  | timing.dueCountsAsReceived && dueDate i <= d = 1
  | otherwise = paidThrough i d `ratioOf` (grossTotal i `minus` creditedThrough i d)

-- | The share of the work done by the end of this day. Work over a period is
-- spread evenly by day, and counted at the end of each month.
earnedShare :: IssuedInvoice -> Day -> Rational
earnedShare i d
  | d >= work.to = 1
  | monthsDone < work.from = 0
  | otherwise = daysIn monthsDone / daysIn work.to
 where
  work = i.terms.work
  monthsDone = lastMonthEnd d
  daysIn end = fromIntegral (diffDays end work.from + 1)

-- | The month ends within the period, and its last day.
earningDays :: Work -> [Day]
earningDays work = takeWhile (< work.to) (iterate nextMonthEnd (monthEnd work.from)) <> [work.to]
 where
  nextMonthEnd = monthEnd . addDays 1
