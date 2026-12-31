{-# LANGUAGE PatternSynonyms #-}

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
import Data.Set qualified as Set
import Data.Time (Day, addDays, diffDays, fromGregorian)
import Data.Time.Calendar (DayPeriod (..), Year, pattern YearMonthDay)
import Data.Time.Calendar.Month (pattern YearMonth)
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
--
-- A credit is an amount with tax. It is split like the invoice itself.
priceAfterCredits :: LiveInvoice -> Day -> Money
priceAfterCredits i d = net i `minus` share (creditedBy i d `ratioOf` gross i) (net i)

-- | How much of the price counts as income by the end of this day.
countedBy :: Method -> LiveInvoice -> Day -> Money
countedBy method i d = case method of
  Cash
    | paidBy i d == gross i `minus` creditedBy i d -> priceAfterCredits i d
    | otherwise -> share (paidBy i d `ratioOf` gross i) (net i)
  Accrual prepayments -> share (accruedShare prepayments i d) (priceAfterCredits i d)

-- | Every day on which income is booked, in order.
bookings :: Method -> LiveInvoice -> [Booking]
bookings method i = filter ((/= mempty) . (.amount)) (concat (zipWith step (Nothing : map Just days) days))
 where
  days = Set.toAscList (Set.fromList (decisiveDays method i))

  step before d = case method of
    Cash -> [Booking d (countedBy Cash i d `minus` maybe mempty (countedBy Cash i) before) cashCause]
    -- Two things can happen on one day: more of the price is reached, and the
    -- price itself drops. They are booked apart, so each has its own reason.
    Accrual prepayments ->
      let reachedBefore = maybe 0 (accruedShare prepayments i) before
          reachedNow = accruedShare prepayments i d
          priceBefore = maybe (net i) (priceAfterCredits i) before
          priceNow = priceAfterCredits i d
          reached = share reachedNow priceBefore
       in [ Booking d (reached `minus` share reachedBefore priceBefore) (accrualCause d)
          , Booking d (share reachedNow priceNow `minus` reached) CreditGiven
          ]
   where
    cashCause = if any ((== d) . (.on)) i.payments then PaymentArrived else CreditGiven

  accrualCause d
    | method == Accrual DeferToNextYear = if earnedShare i d >= accruedShare DeferToNextYear i d then WorkDone else DeferralEnded
    | earnedShare i d >= receivedShare i d = WorkDone
    | d == due i = PaymentFellDue
    | otherwise = PaymentArrived

-- | The days on which the counted amount can change.
decisiveDays :: Method -> LiveInvoice -> [Day]
decisiveDays method i = map (.on) i.payments <> map (.on) i.credits <> accrualDays
 where
  accrualDays = case method of
    Cash -> []
    Accrual IncludeOnReceipt -> due i : earningDays i.terms.work
    Accrual DeferToNextYear ->
      earningDays i.terms.work <> [yearEnd (yearOf d + 1) | d <- due i : map (.on) i.payments <> map (.on) i.credits]

-- | Under accrual: the share of the price that counts by the end of this day.
accruedShare :: Prepayments -> LiveInvoice -> Day -> Rational
accruedShare prepayments i d = case prepayments of
  IncludeOnReceipt -> max (earnedShare i d) (receivedShare i d)
  -- What was received by the end of a year has to be counted by the end of the
  -- next one, whether or not it has been earned by then.
  DeferToNextYear -> max (earnedShare i d) (receivedShare i (yearEnd (lastFullYear - 1)))
 where
  lastFullYear = if d == yearEnd (yearOf d) then yearOf d else yearOf d - 1

-- | The share of the price received by the end of this day. Money that is due
-- counts as received: the right to it is fixed.
receivedShare :: LiveInvoice -> Day -> Rational
receivedShare i d
  | due i <= d = 1
  | otherwise = paidBy i d `ratioOf` (gross i `minus` creditedBy i d)

-- | The share of the work done by the end of this day. Work over a period is
-- spread evenly by day, and counted at the end of each month.
earnedShare :: LiveInvoice -> Day -> Rational
earnedShare i d = case takeWhile (<= d) (earningDays work) of
  [] -> 0
  reached -> daysIn (last reached) / daysIn work.to
 where
  work = i.terms.work
  daysIn end = fromIntegral (diffDays end work.from + 1)

-- | The month ends within the period, and its last day.
earningDays :: Work -> [Day]
earningDays work = takeWhile (< work.to) (iterate nextMonthEnd (monthEnd work.from)) <> [work.to]
 where
  nextMonthEnd = monthEnd . addDays 1
  monthEnd d = let YearMonthDay y m _ = d in periodLastDay (YearMonth y m)

yearEnd :: Year -> Day
yearEnd y = fromGregorian y 12 31

yearOf :: Day -> Year
yearOf d = let YearMonthDay y _ _ = d in y

due :: LiveInvoice -> Day
due i = dueOn i.issuedOn i.terms

paidBy, creditedBy :: LiveInvoice -> Day -> Money
paidBy i d = mconcat [p.value | p <- i.payments, p.on <= d]
creditedBy i d = mconcat [c.value | c <- i.credits, c.on <= d]
