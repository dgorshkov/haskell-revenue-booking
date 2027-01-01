-- | Accounting rules as data: one 'RuleSet' per jurisdiction and year.
--
-- Nothing here knows about a particular country. The rules themselves live in
-- @rules/\<jurisdiction\>/\<year\>.json@, so a new year is a new file.
module Booking.Rules
  ( -- * Rule sets
    Jurisdiction (..)
  , RuleSet (..)
  , RuleChange (..)
  , Citation (..)
  , IncomeRules (..)
  , Cited (..)
  , EntityKind (..)
  , CashAccess (..)
  , GrossReceiptsTest (..)
  , AccrualRule (..)
  , PrepaymentRule (..)
  , Deferral (..)
  , MethodChangeRule (..)

    -- * Sales tax
  , Region (..)
  , Category (..)
  , SalesTaxRule (..)
  , DecidedBy (..)
  , RatePeriod (..)

    -- * The rule book
  , RuleBook
  , RuleError (..)
  , RuleFileError (..)
  , makeRuleBook
  , checkFileName
  , rulesFor
  , yearsCovered
  ) where

import Booking.Calendar
import Booking.Json
import Booking.Money
import Control.Monad (foldM, unless)
import Data.Aeson
  ( FromJSON
  , FromJSONKey (..)
  , ToJSON
  , ToJSONKey (..)
  , defaultJSONKeyOptions
  , genericFromJSONKey
  , genericToJSONKey
  )
import Data.Foldable (for_, traverse_)
import Data.List (nubBy, sortOn, (\\))
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Scientific (Scientific)
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Time (Day, addDays)
import Data.Time.Calendar (Year)
import GHC.Generics (Generic)
import Web.HttpApiData (FromHttpApiData)

newtype Jurisdiction = Jurisdiction Text
  deriving stock (Show)
  deriving newtype (Eq, Ord, ToJSON, FromJSON, FromHttpApiData)

-- | Everything that applies in one jurisdiction in one calendar year.
data RuleSet = RuleSet
  { jurisdiction :: Jurisdiction
  , year :: Year
  , currency :: Text
  , changes :: [RuleChange]
  -- ^ What differs from the year before, in words.
  , income :: IncomeRules
  , salesTax :: [SalesTaxRule]
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Plain RuleSet

data RuleChange = RuleChange
  { title :: Text
  , detail :: Text
  , citation :: Citation
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Plain RuleChange

data Citation = Citation
  { label :: Text
  , url :: Text
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Plain Citation

data IncomeRules = IncomeRules
  { accrual :: AccrualRule
  , cashMethod :: Map EntityKind CashAccess
  -- ^ Who may use the cash method. A kind that is not listed may not.
  , prepayments :: PrepaymentRule
  , methodChange :: Maybe MethodChangeRule
  -- ^ Left out where no kind of company can ever change its method.
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Plain IncomeRules

-- | Accrual counts income when the work is done, or when it is received before that.
data AccrualRule = AccrualRule
  { dueCountsAsReceived :: Bool
  -- ^ Whether money that is due counts as received before it is paid.
  , citation :: Citation
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Plain AccrualRule

newtype Cited = Cited {citation :: Citation}
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Plain Cited

data EntityKind = Corporation | Individual
  deriving stock (Eq, Ord, Show, Generic)
  deriving (ToJSON, FromJSON) via Plain EntityKind

instance ToJSONKey EntityKind where
  toJSONKey = genericToJSONKey defaultJSONKeyOptions

instance FromJSONKey EntityKind where
  fromJSONKey = genericFromJSONKey defaultJSONKeyOptions

data CashAccess
  = Always Cited
  | UpTo GrossReceiptsTest
  | Never Cited
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Tagged CashAccess

-- | Average receipts over the previous years must not exceed a limit.
data GrossReceiptsTest = GrossReceiptsTest
  { limit :: Money
  , averageOverYears :: Int
  , citation :: Citation
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Plain GrossReceiptsTest

data PrepaymentRule = PrepaymentRule
  { deferral :: Deferral
  -- ^ How long income may wait that is received before the work is done.
  , citation :: Citation
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Plain PrepaymentRule

data Deferral = NoDeferral | UntilEndOfNextYear | UntilEarned
  deriving stock (Eq, Ord, Show, Generic, Enum, Bounded)
  deriving (ToJSON, FromJSON) via Plain Deferral

-- | Over how many years the one-off adjustment for a change of method is spread.
data MethodChangeRule = MethodChangeRule
  { increaseOverYears :: Int
  , decreaseOverYears :: Int
  , restDueOnReturnToCash :: Maybe Citation
  -- ^ Present where what is left of an earlier change to accrual counts at once when
  -- the company goes back to cash. Otherwise it stays spread.
  , citation :: Citation
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Plain MethodChangeRule

-- | Where the customer is, as far as sales tax is concerned.
newtype Region = Region Text
  deriving stock (Show)
  deriving newtype (Eq, Ord, ToJSON, FromJSON)

-- | What kind of thing is sold. Open-ended, because rule files define it.
newtype Category = Category Text
  deriving stock (Show)
  deriving newtype (Eq, Ord, ToJSON, FromJSON)

-- | One tax on one kind of product in one place. Several can apply to the same line item.
data SalesTaxRule = SalesTaxRule
  { name :: Text
  -- ^ What the tax is called on an invoice.
  , region :: Region
  , regionName :: Text
  , category :: Category
  , categoryName :: Text
  , decidedBy :: DecidedBy
  , rates :: [RatePeriod]
  , citation :: Citation
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Plain SalesTaxRule

-- | Which date picks the rate when it changes.
data DecidedBy = ServiceStart | PaymentDue | InvoiceDate
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Plain DecidedBy

-- | A rate and the first and last day it applies.
data RatePeriod = RatePeriod
  { from :: Day
  , to :: Day
  , basisPoints :: Scientific
  -- ^ Hundredths of a percent. Some rates have a fraction of one, like 997.5.
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Plain RatePeriod

-- | Rule sets that have been checked, looked up by jurisdiction and year.
newtype RuleBook = RuleBook (Map (Jurisdiction, Year) RuleSet)

-- | A rule that is needed does not exist.
data RuleError
  = NoRulesFor Jurisdiction Year
  | NoSalesTaxRule Region Category Year
  | NoMethodChangeRule Jurisdiction Year
  deriving stock (Eq, Show)

-- | A mistake in the rule files. They are checked when the server starts.
data RuleFileError
  = TwoRuleSetsFor Jurisdiction Year
  | FileNameMismatch FilePath
  | SameTaxTwice Year Region Category Text
  | RatesDoNotCoverYear Year Region Category
  deriving stock (Eq, Show)

-- | Check a list of rule sets and make them searchable.
makeRuleBook :: [RuleSet] -> Either RuleFileError RuleBook
makeRuleBook ruleSets = do
  traverse_ checkRates ruleSets
  traverse_ checkNames ruleSets
  RuleBook <$> foldM add Map.empty ruleSets
 where
  add found rules
    | Map.member key found = Left (TwoRuleSetsFor rules.jurisdiction rules.year)
    | otherwise = Right (Map.insert key rules found)
   where
    key = (rules.jurisdiction, rules.year)

-- | Every sales tax rule has to say something about every day of its year,
-- and never two things about the same day.
checkRates :: RuleSet -> Either RuleFileError ()
checkRates rules = for_ rules.salesTax $ \rule ->
  unless (covers (sortOn (.from) rule.rates)) $
    Left (RatesDoNotCoverYear rules.year rule.region rule.category)
 where
  firstDay = yearStart rules.year
  lastDay = yearEnd rules.year

  covers periods = go firstDay periods
  go expected = \case
    [] -> expected == addDays 1 lastDay
    p : rest -> p.from == expected && p.to >= p.from && go (addDays 1 p.to) rest

-- | On a line item, two taxes with the same name could not be told apart.
checkNames :: RuleSet -> Either RuleFileError ()
checkNames rules = for_ (rules.salesTax \\ nubBy same rules.salesTax) $ \rule ->
  Left (SameTaxTwice rules.year rule.region rule.category rule.name)
 where
  same a b = (a.region, a.category, a.name) == (b.region, b.category, b.name)

-- | A rule file has to be stored under its own jurisdiction and year.
checkFileName :: FilePath -> FilePath -> RuleSet -> Either RuleFileError ()
checkFileName folder file rules
  | folder == Text.unpack name && file == show rules.year <> ".json" = Right ()
  | otherwise = Left (FileNameMismatch (folder <> "/" <> file))
 where
  Jurisdiction name = rules.jurisdiction

-- | The rules of exactly this year. There is no falling back to another year:
-- a report built on last year's rules would look right and be wrong.
rulesFor :: RuleBook -> Jurisdiction -> Year -> Either RuleError RuleSet
rulesFor (RuleBook ruleSets) jurisdiction year =
  maybe (Left (NoRulesFor jurisdiction year)) Right (Map.lookup (jurisdiction, year) ruleSets)

yearsCovered :: RuleBook -> Jurisdiction -> [Year]
yearsCovered (RuleBook ruleSets) jurisdiction = [year | (j, year) <- Map.keys ruleSets, j == jurisdiction]
