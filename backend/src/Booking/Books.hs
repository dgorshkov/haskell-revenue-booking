-- | A company's books, year by year.
--
-- Each year asks its own rules which method applies. When the answer changes,
-- some revenue would be counted twice and some never, so the difference is worked
-- out and added as an adjustment.
module Booking.Books
  ( YearBooks (..)
  , MethodDecision (..)
  , GrossReceiptsTestResult (..)
  , MethodChange (..)
  , Installment (..)
  , MethodSelection (..)
  , keepBooks
  , recognizedByInvoice
  , prepaymentTreatmentFor
  ) where

import Booking.Calendar
import Booking.Company
import Booking.Invoice
import Booking.Json
import Booking.Money
import Booking.Recognition
import Booking.Rules
import Data.Aeson (ToJSON)
import Data.Foldable (fold)
import Data.Function (on)
import Data.List (partition)
import Data.List.NonEmpty (NonEmpty (..), groupBy)
import Data.Map.Lazy qualified as Lazy
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Time.Calendar (Year)
import Data.Traversable (mapAccumM)
import GHC.Generics (Generic)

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

-- | The method used in a year, and what decided it.
data MethodDecision = MethodDecision
  { wanted :: Basis
  , method :: Method
  , cashRule :: Maybe CashAccess
  -- ^ What the rules say about cash, for a company that wants it.
  , receiptsTest :: Maybe GrossReceiptsTestResult
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain MethodDecision

data GrossReceiptsTestResult = GrossReceiptsTestResult
  { average :: Money
  , limit :: Money
  , overYears :: [Year]
  , passed :: Bool
  , citation :: Citation
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain GrossReceiptsTestResult

data MethodChange key = MethodChange
  { adjustment :: Money
  , perInvoice :: Map key Money
  , schedule :: [(Year, Money)]
  , citation :: Citation
  }
  deriving stock (Eq, Show)

data Installment = Installment
  { changedIn :: Year
  , part :: Int
  , parts :: Int
  , amount :: Money
  , acceleratedBy :: Maybe Citation
  -- ^ Why this part and all later ones count now, if they do.
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain Installment

data MethodSelection
  = -- | What the company wants, as far as the rules allow it.
    AsTheRulesSay
  | -- | One method throughout, to compare with.
    AsIfAlways Basis
  deriving stock (Eq, Show)

-- | What a year has to know about the years before it.
data CarriedForward key = CarriedForward
  { method :: Maybe Method
  -- ^ Of the year before. The first year has none.
  , receipts :: Map Year Money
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
    let decision = chooseMethod selection company rules carried.receipts
        methodChanges = maybe False (/= decision.method) carried.method
    changeRule <- if methodChanges then Just <$> methodChangeRule rules else Right Nothing
    let entries = entriesIn decision.method year
        methodChange = changeMethod carried.recognized invoices year decision.method <$> changeRule
        earlierInstallments = case changeRule >>= (.restDueOnReturnToCash) of
          Just citation | decision.method == Cash -> accelerate year citation carried.scheduled
          _ -> carried.scheduled
        (dueNow, dueLater) = partition ((== year) . (.due)) (foldMap (scheduleOf year decision.method) methodChange <> earlierInstallments)
        after =
          CarriedForward
            { method = Just decision.method
            , receipts = Map.insert year (foldMap ((.amount) . snd) entries) carried.receipts
            , recognized = Map.unionsWith (<>) [carried.recognized, foldMap (.perInvoice) methodChange, recognizedByInvoice entries]
            , scheduled = dueLater
            }
    Right (after, YearBooks {year, decision, entries, methodChange, installments = map (.installment) dueNow})

  methodChangeRule rules =
    maybe (Left (NoMethodChangeRule company.jurisdiction rules.year)) Right rules.income.methodChange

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

-- | Which method applies this year.
chooseMethod :: MethodSelection -> Company -> RuleSet -> Map Year Money -> MethodDecision
chooseMethod selection company rules receipts = case selection of
  AsIfAlways basis -> MethodDecision {wanted = basis, method = methodFor basis, cashRule = Nothing, receiptsTest = Nothing}
  AsTheRulesSay -> case company.wants of
    AccrualBasis -> MethodDecision {wanted = AccrualBasis, method = methodFor AccrualBasis, cashRule = Nothing, receiptsTest = Nothing}
    CashBasis ->
      let cashRule = Map.lookup company.kind rules.income.cashMethod
          wantsCash method receiptsTest = MethodDecision {wanted = CashBasis, method, cashRule, receiptsTest}
       in case cashRule of
            Just (Always _) -> wantsCash Cash Nothing
            Just (UpTo receiptsTest) ->
              let result = testReceipts receiptsTest rules.year company.startedIn receipts
               in wantsCash (methodFor (if result.passed then CashBasis else AccrualBasis)) (Just result)
            _ -> wantsCash (methodFor AccrualBasis) Nothing
 where
  methodFor = \case
    CashBasis -> Cash
    AccrualBasis -> Accrual (prepaymentTreatmentFor company rules)

-- | How accrual works for this company: what it chose, as far as the rules allow it.
prepaymentTreatmentFor :: Company -> RuleSet -> PrepaymentTreatment
prepaymentTreatmentFor company rules =
  PrepaymentTreatment
    { dueCountsAsReceived = rules.income.accrual.dueCountsAsReceived
    , deferral = case company.prepayments of
        IncludeOnReceipt -> NoDeferral
        Defer -> rules.income.prepayments.deferral
    }

-- | Compare average receipts over the previous years with the limit. Years before
-- the company existed are left out of the average.
testReceipts :: GrossReceiptsTest -> Year -> Year -> Map Year Money -> GrossReceiptsTestResult
testReceipts rule year firstYear receipts =
  GrossReceiptsTestResult
    { average = share (1 / count) received
    , limit = rule.limit
    , overYears = years
    , -- Compared before rounding, so that one cent above the limit is above it.
      passed = fromInteger received.cents <= count * fromInteger rule.limit.cents
    , citation = rule.citation
    }
 where
  years = [max firstYear (year - fromIntegral rule.averageOverYears) .. year - 1]
  received = mconcat [Map.findWithDefault mempty y receipts | y <- years]
  count = max 1 (fromIntegral (length years)) :: Rational

-- | What the new method would have recognized by the end of last year, less what was
-- recognized. Without this, an invoice could be missed or counted twice.
changeMethod :: (Ord key) => Map key Money -> Map key IssuedInvoice -> Year -> Method -> MethodChangeRule -> MethodChange key
changeMethod recognized invoices year method rule =
  MethodChange
    { adjustment
    , perInvoice
    , schedule = if adjustment == mempty then [] else zip [year ..] (spreadEvenly parts adjustment)
    , citation = rule.citation
    }
 where
  lastDay = yearEnd (year - 1)
  perInvoice = Map.filter (/= mempty) (Map.mapWithKey difference invoices)
  difference key invoice = recognizedThrough method invoice lastDay `minus` Map.findWithDefault mempty key recognized
  adjustment = fold perInvoice
  parts
    | adjustment > mempty = rule.increaseOverYears
    | otherwise = rule.decreaseOverYears

-- | A part of an adjustment, and when it counts.
data ScheduledInstallment = ScheduledInstallment
  { due :: Year
  , changedTo :: Method
  , installment :: Installment
  }

scheduleOf :: Year -> Method -> MethodChange key -> [ScheduledInstallment]
scheduleOf changedIn changedTo change =
  [ ScheduledInstallment {due, changedTo, installment = Installment {changedIn, part, parts = length change.schedule, amount, acceleratedBy = Nothing}}
  | (part, (due, amount)) <- zip [1 ..] change.schedule
  ]

-- | Back on cash, all that is left of an earlier change to accrual counts at once.
accelerate :: Year -> Citation -> [ScheduledInstallment] -> [ScheduledInstallment]
accelerate year citation scheduled = ofCash <> map together (groupBy ((==) `on` (.installment.changedIn)) ofAccrual)
 where
  (ofCash, ofAccrual) = partition ((== Cash) . (.changedTo)) scheduled
  together = \case
    next :| [] -> next
    next :| rest ->
      let Installment {changedIn, part, parts} = next.installment
          amount = foldMap (.installment.amount) (next : rest)
       in next {due = year, installment = Installment {changedIn, part, parts, amount, acceleratedBy = Just citation}}
