-- | A company's books, year by year.
--
-- Each year asks its own rules which method applies. When the answer changes,
-- some revenue would be counted twice and some never, so the difference is worked
-- out and added as an adjustment.
module Booking.Books
  ( YearBooks (..)
  , keepBooks
  , recognizedByInvoice
  ) where

import Booking.Calendar
import Booking.Company
import Booking.Invoice
import Booking.MethodChange
import Booking.MethodDecision
import Booking.Money
import Booking.Recognition
import Booking.Rules
import Data.List (partition)
import Data.Map.Lazy qualified as Lazy
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Time.Calendar (Year)
import Data.Traversable (mapAccumM)

data YearBooks key = YearBooks
  { year :: Year
  , decision :: MethodDecision
  , entries :: [(key, RevenueEntry)]
  , methodChange :: Maybe (MethodChange key)
  -- ^ Present in a year that uses a different method from the one before.
  , installments :: [Installment]
  -- ^ Parts of this and earlier adjustments that count in this year, this one first.
  }
  deriving stock (Eq, Show)

-- | What a year has to know about the years before it.
data CarriedForward key = CarriedForward
  { method :: Maybe Method
  -- ^ Of the year before. The first year has none.
  , receipts :: Map Year Money
  -- ^ For the gross receipts test: what was recognized from invoices in each year.
  -- Adjustments are left out.
  , recognized :: Map key Money
  -- ^ For each invoice, adjustments included.
  , scheduled :: [ScheduledInstallment]
  -- ^ Installments of earlier adjustments that have not counted yet.
  }

-- | Keep the books from the company's first year up to and including this one.
keepBooks :: (Ord key) => RuleBook -> Company -> MethodSelection -> Map key IssuedInvoice -> Year -> Either RuleError [YearBooks key]
keepBooks ruleBook company selection invoices lastYear =
  snd <$> mapAccumM keepYear nothingYet [company.startedIn .. lastYear]
 where
  -- No invoice can be dated before the first year: 'Booking.Invoice.Decide.decide' sees to that.
  nothingYet = CarriedForward {method = Nothing, receipts = Map.empty, recognized = Map.empty, scheduled = []}

  keepYear carried year = do
    rules <- rulesFor ruleBook company.jurisdiction year
    let decision = decideMethod selection company rules carried.receipts
        entries = entriesIn decision.method year
    (methodChange, scheduled) <- case carried.method of
      Just previousMethod | previousMethod /= decision.method -> do
        rule <- maybe (Left (NoMethodChangeRule company.jurisdiction year)) Right rules.income.methodChange
        let change = changeMethod rule year previousMethod decision.method invoices carried.recognized
        Right (Just change, installmentsAfter rule change carried.scheduled)
      _ -> Right (Nothing, carried.scheduled)
    let (dueNow, dueLater) = partition ((== year) . (.due)) scheduled
        next =
          CarriedForward
            { method = Just decision.method
            , receipts = Map.insert year (foldMap ((.amount) . snd) entries) carried.receipts
            , recognized = Map.unionsWith (<>) [carried.recognized, foldMap (.adjustmentByInvoice) methodChange, recognizedByInvoice entries]
            , scheduled = dueLater
            }
    Right (next, YearBooks {year, decision, entries, methodChange, installments = map (.installment) dueNow})

  entriesIn method year = Map.findWithDefault [] year (Map.findWithDefault Map.empty method entriesByMethod)

  -- Worked out once per method, and only for the methods that are used.
  entriesByMethod = Lazy.fromList [(method, entriesByYear method) | method <- everyMethod]
  everyMethod = Cash : [Accrual PrepaymentTreatment {dueCountsAsReceived, deferral} | dueCountsAsReceived <- [False, True], deferral <- [minBound ..]]
  -- Each entry goes to the front, because adding to the end copies the whole list.
  entriesByYear method =
    fmap reverse . Map.fromListWith (<>) $
      [(yearOf entry.on, [(key, entry)]) | (key, invoice) <- Map.toList invoices, entry <- revenueEntries method invoice]

recognizedByInvoice :: (Ord key) => [(key, RevenueEntry)] -> Map key Money
recognizedByInvoice entries = Map.fromListWith (<>) [(key, entry.amount) | (key, entry) <- entries]
