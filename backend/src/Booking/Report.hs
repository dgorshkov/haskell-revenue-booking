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
  , yearlyReport
  , YearInShort (..)
  , yearOverviews
  , asItStood
  ) where

import Booking.Books
import Booking.Calendar
import Booking.Company
import Booking.Invoice
import Booking.Invoice.Event (RecordedEvent (..))
import Booking.Json
import Booking.Money
import Booking.Recognition
import Booking.Rules
import Booking.SalesTax (salesTaxCharged)
import Data.Aeson (ToJSON)
import Data.Bifunctor (first)
import Data.List (find, inits, sortOn)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Maybe (listToMaybe, mapMaybe)
import Data.Text (Text)
import Data.Time (Day, UTCTime (utctDay))
import Data.Time.Calendar (Year)
import GHC.Generics (Generic)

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

-- | In which years one invoice was recognized, seen from the end of this one.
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

yearlyReport :: RuleBook -> Company -> MethodSelection -> Map InvoiceId [RecordedEvent] -> Year -> Either ReportError Report
yearlyReport ruleBook company selection histories year = do
  reports <- reportsThrough ruleBook company selection histories year
  maybe (Left (BeforeTheFirstYear company.startedIn)) Right (find ((== year) . (.year)) reports)

-- | One report for each year. The books are kept from the start in any case,
-- because every year depends on the ones before it.
reportsThrough :: RuleBook -> Company -> MethodSelection -> Map InvoiceId [RecordedEvent] -> Year -> Either ReportError [Report]
reportsThrough ruleBook company selection histories lastYear = do
  invoices <- Map.mapMaybe live <$> Map.traverseWithKey (\key -> first (BrokenHistory key) . replay) histories
  books <- first RulesProblem (keepBooks ruleBook company selection invoices lastYear)
  pure (zipWith (yearReport invoices) books (map reverse (inits books)))
 where
  live = \case
    Issued invoice -> Just invoice
    _ -> Nothing

-- | Every year from the company's first up to and including this one.
yearOverviews :: RuleBook -> Company -> MethodSelection -> Map InvoiceId [RecordedEvent] -> Year -> Either ReportError [YearInShort]
yearOverviews ruleBook company selection histories lastYear =
  map (\r -> YearInShort {year = r.year, decision = r.decision, totals = r.totals})
    <$> reportsThrough ruleBook company selection histories lastYear

-- | Put one year's books into a report. Earlier years come latest first.
yearReport :: Map InvoiceId IssuedInvoice -> YearBooks InvoiceId -> [YearBooks InvoiceId] -> Report
yearReport invoices this earlier =
  Report
    { year = this.year
    , decision = this.decision
    , totals = Totals {sales, adjustment, revenue = sales <> adjustment, salesTax}
    , months = [MonthTotal m (foldMap (.amount) [e | (_, e) <- this.entries, monthOf e.on == m]) | m <- [1 .. 12]]
    , lines = sortOn (\l -> (l.on, l.number)) (concatMap line this.entries)
    , switch = do
        change <- this.methodChange
        before <- listToMaybe earlier
        Just Switch {previously = before.decision.method, total = change.adjustment, citation = change.citation}
    , instalments = this.instalments
    , crossing = mapMaybe (uncurry crossYearInvoice) (Map.toList invoices)
    }
 where
  sales = foldMap ((.amount) . snd) this.entries
  adjustment = foldMap (.amount) this.instalments
  salesTax = mconcat [amount | i <- Map.elems invoices, (d, amount) <- salesTaxCharged i, yearOf d == this.year]

  line (key, e) =
    [ ReportLine
        { invoice = key
        , number = i.number
        , customer = i.terms.customer.name
        , on = e.on
        , amount = e.amount
        , cause = e.cause
        }
    | Just i <- [Map.lookup key invoices]
    ]

  recognizedHere = recognizedByInvoice this
  adjustedHere = adjustedByInvoice this
  recognizedBefore = Map.unionsWith (<>) (concat [[recognizedByInvoice y, adjustedByInvoice y] | y <- earlier])
  recognizedByInvoice y = Map.fromListWith (<>) [(key, e.amount) | (key, e) <- y.entries]
  adjustedByInvoice y = maybe Map.empty (.perInvoice) y.methodChange

  crossYearInvoice key i
    | issuedHere && here /= price = Just crossing
    | not issuedHere && (here /= mempty || adjusted /= mempty) = Just crossing
    | otherwise = Nothing
   where
    issuedHere = yearOf i.issuedOn == this.year
    amountIn = Map.findWithDefault mempty key
    before = amountIn recognizedBefore
    here = amountIn recognizedHere
    adjusted = amountIn adjustedHere
    price = netAfterCreditNotes i (yearEnd this.year)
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

-- | The events we knew of at this moment, for a report on this year.
asItStood :: UTCTime -> Year -> Map InvoiceId [RecordedEvent] -> Either ReportError (Map InvoiceId [RecordedEvent])
asItStood moment year histories
  -- Which method a year uses depends on the years before it, and those were not over.
  | year > yearOf (utctDay moment) = Left (NotStartedYet year)
  | otherwise = Right (Map.filter (not . null) (Map.map (filter ((<= moment) . (.recordedAt))) histories))
