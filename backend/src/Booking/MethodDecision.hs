-- | Which accounting method a company uses in a year, and why.
module Booking.MethodDecision
  ( MethodSelection (..)
  , MethodDecision (..)
  , GrossReceiptsTestResult (..)
  , decideMethod
  , prepaymentTreatmentFor
  ) where

import Booking.Company
import Booking.Json
import Booking.Money
import Booking.Recognition
import Booking.Rules
import Data.Aeson (ToJSON)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Time.Calendar (Year)
import GHC.Generics (Generic)

data MethodSelection
  = -- | What the company wants, as far as the rules allow it.
    AsTheRulesSay
  | -- | One method throughout, to compare with.
    AsIfAlways Basis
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

-- | Which method applies this year.
decideMethod :: MethodSelection -> Company -> RuleSet -> Map Year Money -> MethodDecision
decideMethod selection company rules receipts = case selection of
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
