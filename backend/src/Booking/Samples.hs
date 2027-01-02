-- | Invents a believable year of invoices.
--
-- A plan is turned into dated requests, and every request goes through
-- 'Booking.Invoice.Decide.decide' like a real one. So a sample cannot contain anything
-- that could not have happened.
module Booking.Samples
  ( SampleYear (..)
  , Business (..)
  , SampleError (..)
  , generateSampleYear
  ) where

import Booking.Calendar
import Booking.Company
import Booking.Invoice
import Booking.Invoice.Decide
import Booking.Invoice.Event (RecordedEvent (..))
import Booking.Money
import Booking.Rules
import Booking.SalesTax (salesTaxFor)
import Booking.Samples.Invent
import Control.Monad (when, zipWithM)
import Data.Bifunctor (first)
import Data.List (nub)
import Data.Time (Day, UTCTime (..))
import Data.Time.Calendar (Year)

data SampleError
  = -- | The first and the last that can be chosen.
    YearOutOfRange Year Year
  | -- | The most there can be.
    InvoiceCountOutOfRange Int
  | -- | The least for each invoice, on average.
    NetTotalTooLow Money
  | NotPossible InvoiceError
  deriving stock (Eq, Show)

-- | The most invoices in one sample.
maxInvoices :: Int
maxInvoices = 500

-- | The least net total for each invoice, on average. The smallest invoice gets at least a
-- fifth of the average (see the weights in 'inventInvoices'), which is then still 1.00.
minNetTotalPerInvoice :: Money
minNetTotalPerInvoice = Money 500

-- | The histories of a year's invoices, in order of invoice number. Nothing in them
-- is dated after today, or recorded later than now. The numbers continue after those
-- already used that year.
generateSampleYear :: RuleBook -> Company -> UTCTime -> Day -> Int -> SampleYear -> Either SampleError [[RecordedEvent]]
generateSampleYear ruleBook company now today lastNumberUsed plan = do
  checkPlan company.startedIn lastYear plan
  zipWithM runSteps [lastNumberUsed + 1 ..] (inventInvoices setting plan)
 where
  covered = yearsCovered ruleBook company.jurisdiction
  lastYear = minimum (yearOf today : [maximum covered | not (null covered)])
  setting =
    Setting
      { regions = nub [r.region | Right rules <- [rulesFor ruleBook company.jurisdiction plan.year], r <- rules.salesTax]
      , firstYear = company.startedIn
      , lastIssue = min today (yearEnd plan.year)
      , lastDayWithRules = yearEnd (maximum covered)
      }

  runSteps number steps = first NotPossible $ do
    let context =
          DecisionContext
            { today
            , firstYear = company.startedIn
            , nextNumber = invoiceNumber plan.year number
            , salesTaxOn = salesTaxFor ruleBook company.jurisdiction
            }
        -- The current state is worked out from the events so far, as the API does.
        go history [] = Right history
        go history (step : rest)
          | step.on > today = Right history
          | otherwise = do
              let current = either (const Nothing) Just (replay history)
              event <- decide context step.on (step.command current) current
              go (history <> [RecordedEvent {on = step.on, recordedAt = min now (UTCTime step.on tenInTheMorning), event}]) rest
    go [] steps

  -- In UTC. At that time it is the same day from Hawaii to New Zealand.
  tenInTheMorning = 10 * 60 * 60

checkPlan :: Year -> Year -> SampleYear -> Either SampleError ()
checkPlan firstYear lastYear plan = do
  when (plan.year < firstYear || plan.year > lastYear) $ Left (YearOutOfRange firstYear lastYear)
  when (plan.invoices < 1 || plan.invoices > maxInvoices) $ Left (InvoiceCountOutOfRange maxInvoices)
  when (plan.netTotal < share (fromIntegral plan.invoices) minNetTotalPerInvoice) $ Left (NetTotalTooLow minNetTotalPerInvoice)
