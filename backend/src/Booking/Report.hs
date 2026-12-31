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
  , asItStood
  ) where

import Booking.Books
import Booking.Company
import Booking.Invoice hiding (decide)
import Booking.Json
import Booking.Money
import Booking.Recognition
import Booking.Rules
import Data.Aeson (FromJSON, ToJSON)
import Data.Map.Strict (Map)
import Data.Text (Text)
import Data.Time (Day, UTCTime)
import Data.Time.Calendar (Year)
import GHC.Generics (Generic)

newtype InvoiceId = InvoiceId Int
  deriving stock (Show)
  deriving newtype (Eq, Ord, ToJSON, FromJSON)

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

data ReportError
  = RulesProblem RuleError
  | BrokenHistory InvoiceId ReplayError
  | BeforeTheFirstYear Year
  deriving stock (Eq, Show)

yearlyReport :: RuleBook -> Company -> Policy -> Map InvoiceId [Recorded] -> Year -> Either ReportError Report
yearlyReport = error "not written yet"

-- | The events we knew of at this moment.
asItStood :: UTCTime -> Map InvoiceId [Recorded] -> Map InvoiceId [Recorded]
asItStood = error "not written yet"
