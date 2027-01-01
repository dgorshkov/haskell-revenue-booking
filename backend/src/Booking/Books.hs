-- | A company's books, year by year.
--
-- Each year asks its own rules which method applies. When the answer changes,
-- some income would be counted twice and some never, so the difference is worked
-- out and booked as an adjustment.
module Booking.Books
  ( YearBooks (..)
  , Decision (..)
  , TestResult (..)
  , MethodChange (..)
  , Instalment (..)
  , Policy (..)
  , keepBooks
  , timingFor
  ) where

import Booking.Company
import Booking.Invoice hiding (decide)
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
import Data.Time (fromGregorian)
import Data.Time.Calendar (Year)
import GHC.Generics (Generic)

data YearBooks key = YearBooks
  { year :: Year
  , decision :: Decision
  , sales :: [(key, Booking)]
  , change :: Maybe (MethodChange key)
  -- ^ Present in a year that uses a different method from the one before.
  , instalments :: [Instalment]
  -- ^ Parts of this and earlier adjustments that count in this year, this one first.
  }
  deriving stock (Eq, Show)

-- | The method used in a year, and what decided it.
data Decision = Decision
  { wanted :: Basis
  , method :: Method
  , cashRule :: Maybe CashAccess
  -- ^ What the rules say about cash, for a company that wants it.
  , test :: Maybe TestResult
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain Decision

data TestResult = TestResult
  { average :: Money
  , limit :: Money
  , overYears :: [Year]
  , passed :: Bool
  , citation :: Citation
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain TestResult

data MethodChange key = MethodChange
  { total :: Money
  , perInvoice :: Map key Money
  , schedule :: [(Year, Money)]
  , citation :: Citation
  }
  deriving stock (Eq, Show)

data Instalment = Instalment
  { changedIn :: Year
  , part :: Int
  , parts :: Int
  , amount :: Money
  , broughtForward :: Maybe Citation
  -- ^ Why this part and all later ones count now, if they do.
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain Instalment

data Policy
  = -- | What the company wants, as far as the rules allow it.
    AsTheRulesSay
  | -- | One method throughout, to compare with.
    AsIfAlways Basis
  deriving stock (Eq, Show)

-- | Keep the books from the company's first year up to and including this one.
keepBooks :: (Ord key) => RuleBook -> Company -> Policy -> Map key LiveInvoice -> Year -> Either RuleError [YearBooks key]
keepBooks book company policy invoices lastYear = go firstYear Nothing Map.empty mempty []
 where
  -- No invoice can be dated before this year: 'Booking.Invoice.decide' sees to that.
  firstYear = company.startedIn

  -- Receipts so far by year, what has been counted per invoice, and the
  -- parts of adjustments that are still to come.
  go year previous receipts counted toCome
    | year > lastYear = Right []
    | otherwise = do
        rules <- rulesFor book company.jurisdiction year
        let decision = decide policy company rules firstYear receipts
        (change, earlier) <- case previous of
          Just method | method /= decision.method -> do
            rule <- maybe (Left (NoMethodChangeRule company.jurisdiction year)) Right rules.income.methodChange
            let early = if decision.method == Cash then maybe id (bringForward year) rule.restDueOnReturnToCash else id
            Right (Just (methodChange rule counted invoices year decision.method), early toCome)
          _ -> Right (Nothing, toCome)
        let sales = salesIn decision.method year
            perInvoice = maybe Map.empty (.perInvoice) change
            countedNow = Map.unionsWith (<>) [counted, perInvoice, Map.fromListWith (<>) [(key, b.amount) | (key, b) <- sales]]
            (now, later) = partition ((== year) . (.due)) (maybe [] (partsOf year decision.method) change <> earlier)
            books =
              YearBooks
                { year
                , decision
                , sales
                , change
                , instalments = map (.instalment) now
                }
        (books :) <$> go (year + 1) (Just decision.method) (Map.insert year (foldMap ((.amount) . snd) sales) receipts) countedNow later

  salesIn method year = Map.findWithDefault [] year (salesByYear method)

  -- Worked out once per method, and only for the methods that are used.
  salesByYear method = Map.findWithDefault Map.empty method salesByMethod
  salesByMethod = Lazy.fromList [(method, group method) | method <- everyMethod]
  everyMethod = Cash : [Accrual Timing {dueCountsAsReceived, deferral} | dueCountsAsReceived <- [False, True], deferral <- [minBound ..]]
  -- Each booking goes to the front, because adding to the end copies the whole list.
  group method =
    fmap reverse . Map.fromListWith (<>) $
      [(yearOf b.on, [(key, b)]) | (key, i) <- Map.toList invoices, b <- bookings method i]

-- | Which method applies this year.
decide :: Policy -> Company -> RuleSet -> Year -> Map Year Money -> Decision
decide policy company rules firstYear receipts = case policy of
  AsIfAlways basis -> Decision {wanted = basis, method = methodFor basis, cashRule = Nothing, test = Nothing}
  AsTheRulesSay -> case company.wants of
    AccrualBasis -> Decision {wanted = AccrualBasis, method = methodFor AccrualBasis, cashRule = Nothing, test = Nothing}
    CashBasis ->
      let cashRule = Map.lookup company.kind rules.income.cashMethod
          wantsCash method test = Decision {wanted = CashBasis, method, cashRule, test}
       in case cashRule of
            Just (Always _) -> wantsCash Cash Nothing
            Just (UpTo receiptsTest) ->
              let result = testReceipts receiptsTest rules.year firstYear receipts
               in wantsCash (methodFor (if result.passed then CashBasis else AccrualBasis)) (Just result)
            _ -> wantsCash (methodFor AccrualBasis) Nothing
 where
  methodFor = \case
    CashBasis -> Cash
    AccrualBasis -> Accrual (timingFor company rules)

-- | How accrual works for this company: what it chose, as far as the rules allow it.
timingFor :: Company -> RuleSet -> Timing
timingFor company rules =
  Timing
    { dueCountsAsReceived = rules.income.accrual.dueCountsAsReceived
    , deferral = case company.prepayments of
        IncludeOnReceipt -> NoDeferral
        Defer -> rules.income.prepayments.deferral
    }

-- | Compare average receipts over the previous years with the limit. Years before
-- the company existed are left out of the average.
testReceipts :: ReceiptsTest -> Year -> Year -> Map Year Money -> TestResult
testReceipts rule year firstYear receipts =
  TestResult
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

-- | What the new method would have counted by the end of last year, less what was
-- counted. Without this, an invoice could be missed or counted twice.
methodChange :: (Ord key) => MethodChangeRule -> Map key Money -> Map key LiveInvoice -> Year -> Method -> MethodChange key
methodChange rule counted invoices year method =
  MethodChange
    { total
    , perInvoice
    , schedule = if total == mempty then [] else zip [year ..] (spreadEvenly parts total)
    , citation = rule.citation
    }
 where
  lastDay = fromGregorian (year - 1) 12 31
  perInvoice = Map.filter (/= mempty) (Map.mapWithKey difference invoices)
  difference key i = countedBy method i lastDay `minus` Map.findWithDefault mempty key counted
  total = fold perInvoice
  parts
    | total > mempty = rule.increaseOverYears
    | otherwise = rule.decreaseOverYears

-- | A part of an adjustment, and when it counts.
data Planned = Planned
  { due :: Year
  , changedTo :: Method
  , instalment :: Instalment
  }

partsOf :: Year -> Method -> MethodChange key -> [Planned]
partsOf changedIn changedTo change =
  [ Planned {due, changedTo, instalment = Instalment {changedIn, part, parts = length change.schedule, amount, broughtForward = Nothing}}
  | (part, (due, amount)) <- zip [1 ..] change.schedule
  ]

-- | Back on cash, all that is left of an earlier change to accrual counts at once.
bringForward :: Year -> Citation -> [Planned] -> [Planned]
bringForward year rule toCome = ofCash <> map together (groupBy ((==) `on` (.instalment.changedIn)) ofAccrual)
 where
  (ofCash, ofAccrual) = partition ((== Cash) . (.changedTo)) toCome
  together = \case
    next :| [] -> next
    next :| rest ->
      let Instalment {changedIn, part, parts} = next.instalment
          amount = foldMap (.instalment.amount) (next : rest)
       in next {due = year, instalment = Instalment {changedIn, part, parts, amount, broughtForward = Just rule}}
