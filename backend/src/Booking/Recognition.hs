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
recognizedThrough method invoice day = case method of
  Cash
    -- Settled in full, all that is left counts. The share below can be a cent off when
    -- a credit note splits at exactly half a cent, because both parts are rounded up.
    | paidThrough invoice day == grossTotal invoice `minus` creditedThrough invoice day -> netAfterCreditNotes invoice day
    | otherwise -> share (paidThrough invoice day `ratioOf` grossTotal invoice) (netTotal invoice)
  Accrual treatment -> share (recognizedShare treatment invoice day) (netAfterCreditNotes invoice day)

-- | Everything that is recognized, in order of date.
--
-- Two things can happen on one day: more of the net total is recognized, and a credit
-- note lowers it. They are separate entries, so that each has its own reason.
revenueEntries :: Method -> IssuedInvoice -> [RevenueEntry]
revenueEntries method invoice = filter ((/= mempty) . (.amount)) (concat (zipWith entriesOn (Nothing : map Just days) days))
 where
  days = Set.toAscList (Set.fromList (recognitionDays method invoice))

  entriesOn previous day =
    [ RevenueEntry day (beforeCreditNotes `minus` soFar) (causeOn method invoice day)
    , RevenueEntry day (recognizedThrough method invoice day `minus` beforeCreditNotes) CreditNoteIssued
    ]
   where
    soFar = maybe mempty (recognizedThrough method invoice) previous
    -- As if no credit note had been issued since.
    beforeCreditNotes = recognizedThrough method invoice {creditNotes = [c | c <- invoice.creditNotes, maybe False (c.on <=) previous]} day

-- | Why more of an invoice is recognized on this day.
causeOn :: Method -> IssuedInvoice -> Day -> Cause
causeOn method invoice day = case method of
  Cash -> PaymentReceived
  Accrual treatment
    | earnedShare invoice day >= recognizedShare treatment invoice day -> WorkDone
    | treatment.deferral /= NoDeferral -> DeferralEnded
    | treatment.dueCountsAsReceived && day == dueDate invoice -> PaymentFellDue
    | otherwise -> PaymentReceived

-- | The days on which the recognized amount can change.
recognitionDays :: Method -> IssuedInvoice -> [Day]
recognitionDays method invoice = map (.on) invoice.payments <> map (.on) invoice.creditNotes <> accrualDays
 where
  accrualDays = case method of
    Cash -> []
    Accrual treatment -> monthlyEarningDays invoice.content.work <> case treatment.deferral of
      NoDeferral -> dueDays treatment
      -- A credit note counts here too: the less there is to pay, the larger the share received.
      UntilEndOfNextYear -> [yearEnd (yearOf received + 1) | received <- dueDays treatment <> map (.on) invoice.payments <> map (.on) invoice.creditNotes]
      UntilEarned -> []
  dueDays treatment = [dueDate invoice | treatment.dueCountsAsReceived]

-- | Under accrual: the share of the net total that is recognized by the end of this day.
recognizedShare :: PrepaymentTreatment -> IssuedInvoice -> Day -> Rational
recognizedShare treatment invoice day = case treatment.deferral of
  NoDeferral -> max (earnedShare invoice day) (receivedShare treatment invoice day)
  -- What was received by the end of a year has to be recognized by the end of the
  -- next one, whether or not it has been earned by then.
  UntilEndOfNextYear -> max (earnedShare invoice day) (receivedShare treatment invoice (yearEnd (lastFullYear - 1)))
  UntilEarned -> earnedShare invoice day
 where
  lastFullYear = if day == yearEnd (yearOf day) then yearOf day else yearOf day - 1

-- | The share of the gross total received by the end of this day. Under some rules,
-- money that is due counts as received: the right to it is fixed.
receivedShare :: PrepaymentTreatment -> IssuedInvoice -> Day -> Rational
receivedShare treatment invoice day
  | treatment.dueCountsAsReceived && dueDate invoice <= day = 1
  | otherwise = paidThrough invoice day `ratioOf` (grossTotal invoice `minus` creditedThrough invoice day)

-- | The share of the work done by the end of this day. Work over a period is
-- spread evenly by day, and recognized at the end of each month.
earnedShare :: IssuedInvoice -> Day -> Rational
earnedShare invoice day
  | day >= work.to = 1
  | lastMonthEnded < work.from = 0
  | otherwise = daysIn lastMonthEnded / daysIn work.to
 where
  work = invoice.content.work
  lastMonthEnded = lastMonthEnd day
  daysIn end = fromIntegral (diffDays end work.from + 1)

-- | The month ends within the period, and its last day.
monthlyEarningDays :: Work -> [Day]
monthlyEarningDays work = takeWhile (< work.to) (iterate nextMonthEnd (monthEnd work.from)) <> [work.to]
 where
  nextMonthEnd = monthEnd . addDays 1
