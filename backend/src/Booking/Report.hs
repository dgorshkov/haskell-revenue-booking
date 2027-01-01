-- | The revenue report for one company and one year.
--
-- A report is worked out from events and rules each time it is asked for. No total
-- is stored, so a report cannot disagree with the invoices behind it.
module Booking.Report
  ( Report (..)
  , Totals (..)
  , MonthTotal (..)
  , ReportEntry (..)
  , MethodChangeSummary (..)
  , ReportError (..)
  , yearlyReport
  , YearOverview (..)
  , yearOverviews
  , asItStood
  ) where

import Booking.Books
import Booking.Calendar
import Booking.Company
import Booking.CrossYear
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
import Data.Maybe (listToMaybe)
import Data.Text (Text)
import Data.Time (Day, UTCTime (utctDay))
import Data.Time.Calendar (Year)
import GHC.Generics (Generic)

data Report = Report
  { year :: Year
  , decision :: MethodDecision
  , totals :: Totals
  , months :: [MonthTotal]
  , entries :: [ReportEntry]
  , methodChange :: Maybe MethodChangeSummary
  , installments :: [Installment]
  , crossYearInvoices :: [CrossYearInvoice]
  -- ^ Invoices that belong partly or wholly to another year than their issue date.
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain Report

data Totals = Totals
  { fromInvoices :: Money
  , fromAdjustments :: Money
  -- ^ The installments of this year. The whole adjustment is in 'MethodChangeSummary'.
  , revenue :: Money
  -- ^ Both together.
  , salesTax :: Money
  -- ^ Charged to customers. It is owed to the state and is not revenue.
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain Totals

data MonthTotal = MonthTotal {month :: Int, fromInvoices :: Money}
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain MonthTotal

data ReportEntry = ReportEntry
  { invoiceId :: InvoiceId
  , number :: InvoiceNumber
  , customer :: Text
  , on :: Day
  , amount :: Money
  , cause :: Cause
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain ReportEntry

-- | This year uses a different method from the year before.
data MethodChangeSummary = MethodChangeSummary
  { previousMethod :: Method
  , adjustment :: Money
  , citation :: Citation
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain MethodChangeSummary

-- | One row of an overview over several years.
data YearOverview = YearOverview
  { year :: Year
  , decision :: MethodDecision
  , totals :: Totals
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain YearOverview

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
  invoices <- Map.mapMaybe live <$> Map.traverseWithKey (\invoiceId -> first (BrokenHistory invoiceId) . replay) histories
  books <- first RulesProblem (keepBooks ruleBook company selection invoices lastYear)
  pure (zipWith (yearReport invoices) books (map reverse (inits books)))
 where
  live = \case
    Issued invoice -> Just invoice
    _ -> Nothing

-- | Every year from the company's first up to and including this one.
yearOverviews :: RuleBook -> Company -> MethodSelection -> Map InvoiceId [RecordedEvent] -> Year -> Either ReportError [YearOverview]
yearOverviews ruleBook company selection histories lastYear =
  map (\report -> YearOverview {year = report.year, decision = report.decision, totals = report.totals})
    <$> reportsThrough ruleBook company selection histories lastYear

-- | Put one year's books into a report. Earlier years come latest first.
yearReport :: Map InvoiceId IssuedInvoice -> YearBooks InvoiceId -> [YearBooks InvoiceId] -> Report
yearReport invoices thisYear earlierYears =
  Report
    { year = thisYear.year
    , decision = thisYear.decision
    , totals = Totals {fromInvoices, fromAdjustments, revenue = fromInvoices <> fromAdjustments, salesTax}
    , months = [MonthTotal month (foldMap (.amount) [entry | (_, entry) <- thisYear.entries, monthOf entry.on == month]) | month <- [1 .. 12]]
    , entries = sortOn (\entry -> (entry.on, entry.number)) (concatMap reportEntry thisYear.entries)
    , methodChange = do
        change <- thisYear.methodChange
        yearBefore <- listToMaybe earlierYears
        Just MethodChangeSummary {previousMethod = yearBefore.decision.method, adjustment = change.adjustment, citation = change.citation}
    , installments = thisYear.installments
    , crossYearInvoices = crossYearInvoices invoices thisYear earlierYears
    }
 where
  fromInvoices = foldMap ((.amount) . snd) thisYear.entries
  fromAdjustments = foldMap (.amount) thisYear.installments
  salesTax = mconcat [amount | invoice <- Map.elems invoices, (day, amount) <- salesTaxCharged invoice, yearOf day == thisYear.year]

  reportEntry (invoiceId, entry) =
    [ ReportEntry
        { invoiceId
        , number = invoice.number
        , customer = invoice.content.customer.name
        , on = entry.on
        , amount = entry.amount
        , cause = entry.cause
        }
    | Just invoice <- [Map.lookup invoiceId invoices]
    ]

-- | The events we knew of at this moment, for a report on this year.
asItStood :: UTCTime -> Year -> Map InvoiceId [RecordedEvent] -> Either ReportError (Map InvoiceId [RecordedEvent])
asItStood moment year histories
  -- Which method a year uses depends on the years before it, and those were not over.
  | year > yearOf (utctDay moment) = Left (NotStartedYet year)
  | otherwise = Right (Map.filter (not . null) (Map.map (filter ((<= moment) . (.recordedAt))) histories))
