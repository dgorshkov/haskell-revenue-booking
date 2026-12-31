-- | Invents a believable year of invoices.
--
-- A plan is turned into dated requests, and every request goes through
-- 'Booking.Invoice.decide' like a real one. So a sample cannot contain anything
-- that could not have happened.
module Booking.Samples
  ( SampleYear (..)
  , Business (..)
  , SampleError (..)
  , sampleYear
  , demoCompanies
  ) where

import Booking.Company
import Booking.Invoice
import Booking.Json
import Booking.Money
import Booking.Rules
import Data.Aeson (FromJSON)
import Data.Time (Day)
import Data.Time.Calendar (Year)
import GHC.Generics (Generic)

data SampleYear = SampleYear
  { year :: Year
  , business :: Business
  , sales :: Money
  -- ^ Roughly what the invoices should add up to, without tax.
  , invoices :: Int
  , seed :: Int
  -- ^ The same seed gives the same invoices.
  }
  deriving stock (Eq, Show, Generic)
  deriving (FromJSON) via Plain SampleYear

data Business = Projects | Subscriptions | ProjectsAndSubscriptions
  deriving stock (Eq, Show, Generic)
  deriving (FromJSON) via Plain Business

data SampleError
  = YearNotOpen Year Year
  | TooManyOrFew Int
  | SalesNotPositive
  | NotPossible InvoiceError
  deriving stock (Eq, Show)

-- | The most invoices in one sample.
mostInvoices :: Int
mostInvoices = 500

-- | The histories of a year's invoices, in order of invoice number. Nothing in them
-- is dated after today. The numbers continue after those already used that year.
sampleYear :: RuleBook -> Company -> Day -> Int -> SampleYear -> Either SampleError [[Recorded]]
sampleYear = error "not written yet"

-- | Three companies that show what the rules do, with a sample for each year up to
-- and including this one.
demoCompanies :: Year -> [(Company, [SampleYear])]
demoCompanies = error "not written yet"
