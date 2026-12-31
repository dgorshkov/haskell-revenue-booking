-- | The revenue report for one company and one year.
--
-- A report is worked out from events and rules each time it is asked for. No total
-- is stored, so a report cannot disagree with the invoices behind it.
module Booking.Report
  ( Report (..)
  , Totals (..)
  , MonthTotal (..)
  , ReportLine (..)
  , Crossing (..)
  , Awaiting (..)
  , Switch (..)
  , ReportError (..)
  , InvoiceId (..)
  , yearlyReport
  , YearInShort (..)
  , yearsInShort
  , asItStood
  ) where

import Booking.Books
import Booking.Company
import Booking.Invoice hiding (decide)
import Booking.Json
import Booking.Money
import Booking.Recognition
import Booking.Rules
import Booking.SalesTax (taxCharged)
import Data.Aeson (FromJSON, ToJSON)
import Data.Bifunctor (first)
import Data.List (find, inits, sortOn)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Maybe (listToMaybe, mapMaybe)
import Data.Text (Text)
import Data.Time (Day, UTCTime (utctDay), fromGregorian, toGregorian)
import Data.Time.Calendar (Year)
import GHC.Generics (Generic)
import Web.HttpApiData (FromHttpApiData)

newtype InvoiceId = InvoiceId Int
  deriving stock (Show)
  deriving newtype (Eq, Ord, ToJSON, FromJSON, FromHttpApiData)

data Report = Report
  { year :: Year
  , decision :: Decision
  , totals :: Totals
  , months :: [MonthTotal]
  , lines :: [ReportLine]
  , switch :: Maybe Switch
  , instalments :: [Instalment]
  , crossing :: [Crossing]
  -- ^ Invoices that belong partly or wholly to another year than their issue date.
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain Report

data Totals = Totals
  { sales :: Money
  , adjustment :: Money
  , revenue :: Money
  -- ^ Sales and adjustment together.
  , salesTax :: Money
  -- ^ Charged to customers. It is owed to the state and is not revenue.
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain Totals

data MonthTotal = MonthTotal {month :: Int, sales :: Money}
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain MonthTotal

data ReportLine = ReportLine
  { invoice :: InvoiceId
  , number :: InvoiceNumber
  , customer :: Text
  , on :: Day
  , amount :: Money
  , cause :: Cause
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain ReportLine

-- | Where the price of one invoice was counted, seen from the end of the year.
data Crossing = Crossing
  { invoice :: InvoiceId
  , number :: InvoiceNumber
  , customer :: Text
  , issuedOn :: Day
  , price :: Money
  , before :: Money
  , here :: Money
  , adjusted :: Money
  -- ^ Settled by this year's change of method.
  , remaining :: Money
  , awaiting :: Maybe Awaiting
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain Crossing

-- | What has to happen before the remaining amount counts.
data Awaiting = AwaitingPayment | AwaitingWork
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain Awaiting

-- | This year uses another method than the year before.
data Switch = Switch
  { previously :: Method
  , total :: Money
  , citation :: Citation
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain Switch

-- | One row of an overview over several years.
data YearInShort = YearInShort
  { year :: Year
  , decision :: Decision
  , totals :: Totals
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain YearInShort

data ReportError
  = RulesProblem RuleError
  | BrokenHistory InvoiceId ReplayError
  | BeforeTheFirstYear Year
  | -- | Asked for as it stood on a day before this year.
    NotStartedYet Year
  deriving stock (Eq, Show)

yearlyReport :: RuleBook -> Company -> Policy -> Map InvoiceId [Recorded] -> Year -> Either ReportError Report
yearlyReport book company policy histories year = do
  reports <- reportsThrough book company policy histories year
  maybe (Left (BeforeTheFirstYear company.startedIn)) Right (find ((== year) . (.year)) reports)

-- | One report for each year. The books are kept from the start in any case,
-- because every year depends on the ones before it.
reportsThrough :: RuleBook -> Company -> Policy -> Map InvoiceId [Recorded] -> Year -> Either ReportError [Report]
reportsThrough book company policy histories lastYear = do
  invoices <- Map.mapMaybe live <$> Map.traverseWithKey (\key -> first (BrokenHistory key) . replay) histories
  books <- first RulesProblem (keepBooks book company policy invoices lastYear)
  pure (zipWith (reportOn invoices) books (map reverse (inits books)))
 where
  live = \case
    Live invoice -> Just invoice
    _ -> Nothing

-- | Every year from the company's first up to and including this one.
yearsInShort :: RuleBook -> Company -> Policy -> Map InvoiceId [Recorded] -> Year -> Either ReportError [YearInShort]
yearsInShort book company policy histories lastYear =
  map (\r -> YearInShort {year = r.year, decision = r.decision, totals = r.totals})
    <$> reportsThrough book company policy histories lastYear

-- | Put one year's books into a report. Earlier years come latest first.
reportOn :: Map InvoiceId LiveInvoice -> YearBooks InvoiceId -> [YearBooks InvoiceId] -> Report
reportOn invoices this earlier =
  Report
    { year = this.year
    , decision = this.decision
    , totals = Totals {sales, adjustment, revenue = sales <> adjustment, salesTax}
    , months = [MonthTotal m (foldMap (.amount) [b | (_, b) <- this.sales, monthOf b.on == m]) | m <- [1 .. 12]]
    , lines = sortOn (\l -> (l.on, l.number)) (concatMap line this.sales)
    , switch = do
        change <- this.change
        before <- listToMaybe earlier
        Just Switch {previously = before.decision.method, total = change.total, citation = change.citation}
    , instalments = this.instalments
    , crossing = mapMaybe (uncurry crossingOf) (Map.toList invoices)
    }
 where
  sales = foldMap ((.amount) . snd) this.sales
  adjustment = foldMap (.amount) this.instalments
  salesTax = mconcat [amount | i <- Map.elems invoices, (d, amount) <- taxCharged i, yearOf d == this.year]

  line (key, b) =
    [ ReportLine
        { invoice = key
        , number = i.number
        , customer = i.terms.customer.name
        , on = b.on
        , amount = b.amount
        , cause = b.cause
        }
    | Just i <- [Map.lookup key invoices]
    ]

  salesHere = salesByInvoice this
  adjustedHere = adjustedByInvoice this
  countedBefore = Map.unionsWith (<>) (concat [[salesByInvoice y, adjustedByInvoice y] | y <- earlier])
  salesByInvoice y = Map.fromListWith (<>) [(key, b.amount) | (key, b) <- y.sales]
  adjustedByInvoice y = maybe Map.empty (.perInvoice) y.change

  crossingOf key i
    | issuedHere && here /= price = Just crossing
    | not issuedHere && (here /= mempty || adjusted /= mempty) = Just crossing
    | otherwise = Nothing
   where
    issuedHere = yearOf i.issuedOn == this.year
    amountIn = Map.findWithDefault mempty key
    before = amountIn countedBefore
    here = amountIn salesHere
    adjusted = amountIn adjustedHere
    price = priceAfterCredits i (fromGregorian this.year 12 31)
    remaining = price `minus` (before <> here <> adjusted)
    crossing =
      Crossing
        { invoice = key
        , number = i.number
        , customer = i.terms.customer.name
        , issuedOn = i.issuedOn
        , price
        , before
        , here
        , adjusted
        , remaining
        , awaiting = if remaining == mempty then Nothing else Just awaited
        }

  awaited = case this.decision.method of
    Cash -> AwaitingPayment
    Accrual _ -> AwaitingWork

monthOf :: Day -> Int
monthOf d = let (_, m, _) = toGregorian d in m

-- | The events we knew of at this moment, for a report on this year.
asItStood :: UTCTime -> Year -> Map InvoiceId [Recorded] -> Either ReportError (Map InvoiceId [Recorded])
asItStood moment year histories
  -- Which method a year uses depends on the years before it, and those were not over.
  | year > yearOf (utctDay moment) = Left (NotStartedYet year)
  | otherwise = Right (Map.filter (not . null) (Map.map (filter ((<= moment) . (.recordedAt))) histories))
