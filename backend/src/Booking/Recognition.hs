-- | When one invoice counts as revenue.
--
-- Everything here follows from one question: how much of this invoice has been
-- recognized by the end of a given day? 'recognizedThrough' answers it, and
-- 'revenueEntries' lists the days on which the answer changes.
module Booking.Recognition
  ( Method (..)
  , PrepaymentTreatment (..)
  , RevenueEntry (..)
  , Cause (..)
  , recognizedThrough
  , revenueEntries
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
  = -- | Revenue counts when the money arrives.
    Cash
  | -- | Revenue counts when the work is done, or when it is received before that.
    Accrual PrepaymentTreatment
  deriving stock (Eq, Ord, Show, Generic)
  deriving (ToJSON, FromJSON) via Tagged Method

-- | What accrual does with money that is received before the work is done.
data PrepaymentTreatment = PrepaymentTreatment
  { dueCountsAsReceived :: Bool
  , deferral :: Deferral
  }
  deriving stock (Eq, Ord, Show, Generic)
  deriving (ToJSON, FromJSON) via Plain PrepaymentTreatment

-- | An amount that is recognized on one day, and why.
data RevenueEntry = RevenueEntry
  { on :: Day
  , amount :: Money
  , cause :: Cause
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain RevenueEntry

data Cause = PaymentReceived | PaymentFellDue | WorkDone | DeferralEnded | CreditNoteIssued
  deriving stock (Eq, Ord, Show, Generic)
  deriving (ToJSON) via Plain Cause

-- | How much of the net total is recognized by the end of this day.
recognizedThrough :: Method -> IssuedInvoice -> Day -> Money
recognizedThrough method i d = case method of
  Cash
    -- Settled in full, all that is left counts. The share below can be a cent off when
    -- a credit note splits at exactly half a cent, because both parts are rounded up.
    | paidThrough i d == grossTotal i `minus` creditedThrough i d -> netAfterCreditNotes i d
    | otherwise -> share (paidThrough i d `ratioOf` grossTotal i) (netTotal i)
  Accrual treatment -> share (recognizedShare treatment i d) (netAfterCreditNotes i d)

-- | Everything that is recognized, in order of date.
--
-- Two things can happen on one day: more of the net total is recognized, and a credit
-- note lowers it. They are separate entries, so that each has its own reason.
revenueEntries :: Method -> IssuedInvoice -> [RevenueEntry]
revenueEntries method i = filter ((/= mempty) . (.amount)) (concat (zipWith entriesOn (Nothing : map Just days) days))
 where
  days = Set.toAscList (Set.fromList (recognitionDays method i))

  entriesOn previous d =
    [ RevenueEntry d (beforeCreditNotes `minus` soFar) (causeOn method i d)
    , RevenueEntry d (recognizedThrough method i d `minus` beforeCreditNotes) CreditNoteIssued
    ]
   where
    soFar = maybe mempty (recognizedThrough method i) previous
    -- As if no credit note had been issued since.
    beforeCreditNotes = recognizedThrough method i {creditNotes = [c | c <- i.creditNotes, Just c.on <= previous]} d

-- | Why more of an invoice is recognized on this day.
causeOn :: Method -> IssuedInvoice -> Day -> Cause
causeOn method i d = case method of
  Cash -> PaymentReceived
  Accrual treatment
    | earnedShare i d >= recognizedShare treatment i d -> WorkDone
    | treatment.deferral /= NoDeferral -> DeferralEnded
    | treatment.dueCountsAsReceived && d == dueDate i -> PaymentFellDue
    | otherwise -> PaymentReceived

-- | The days on which the recognized amount can change.
recognitionDays :: Method -> IssuedInvoice -> [Day]
recognitionDays method i = map (.on) i.payments <> map (.on) i.creditNotes <> accrualDays
 where
  accrualDays = case method of
    Cash -> []
    Accrual treatment -> monthlyEarningDays i.content.work <> case treatment.deferral of
      NoDeferral -> dueDays treatment
      UntilEndOfNextYear -> [yearEnd (yearOf d + 1) | d <- dueDays treatment <> map (.on) i.payments <> map (.on) i.creditNotes]
      UntilEarned -> []
  dueDays treatment = [dueDate i | treatment.dueCountsAsReceived]

-- | Under accrual: the share of the net total that is recognized by the end of this day.
recognizedShare :: PrepaymentTreatment -> IssuedInvoice -> Day -> Rational
recognizedShare treatment i d = case treatment.deferral of
  NoDeferral -> max (earnedShare i d) (receivedShare treatment i d)
  -- What was received by the end of a year has to be recognized by the end of the
  -- next one, whether or not it has been earned by then.
  UntilEndOfNextYear -> max (earnedShare i d) (receivedShare treatment i (yearEnd (lastFullYear - 1)))
  UntilEarned -> earnedShare i d
 where
  lastFullYear = if d == yearEnd (yearOf d) then yearOf d else yearOf d - 1

-- | The share of the gross total received by the end of this day. Under some rules,
-- money that is due counts as received: the right to it is fixed.
receivedShare :: PrepaymentTreatment -> IssuedInvoice -> Day -> Rational
receivedShare treatment i d
  | treatment.dueCountsAsReceived && dueDate i <= d = 1
  | otherwise = paidThrough i d `ratioOf` (grossTotal i `minus` creditedThrough i d)

-- | The share of the work done by the end of this day. Work over a period is
-- spread evenly by day, and recognized at the end of each month.
earnedShare :: IssuedInvoice -> Day -> Rational
earnedShare i d
  | d >= work.to = 1
  | monthsDone < work.from = 0
  | otherwise = daysIn monthsDone / daysIn work.to
 where
  work = i.content.work
  monthsDone = lastMonthEnd d
  daysIn end = fromIntegral (diffDays end work.from + 1)

-- | The month ends within the period, and its last day.
monthlyEarningDays :: Work -> [Day]
monthlyEarningDays work = takeWhile (< work.to) (iterate nextMonthEnd (monthEnd work.from)) <> [work.to]
 where
  nextMonthEnd = monthEnd . addDays 1
