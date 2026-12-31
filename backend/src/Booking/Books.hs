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
  ) where

import Booking.Company
import Booking.Invoice
import Booking.Json
import Booking.Money
import Booking.Recognition
import Booking.Rules
import Data.Aeson (ToJSON)
import Data.Map.Strict (Map)
import Data.Time.Calendar (Year)
import GHC.Generics (Generic)

data YearBooks key = YearBooks
  { year :: Year
  , decision :: Decision
  , sales :: [(key, Booking)]
  , change :: Maybe (MethodChange key)
  -- ^ Present in a year that uses a different method from the one before.
  , instalments :: [Instalment]
  -- ^ Parts of this and earlier adjustments that count in this year.
  }
  deriving stock (Eq, Show)

-- | The method used in a year, and what decided it.
data Decision = Decision
  { wanted :: Basis
  , method :: Method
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
keepBooks = error "not written yet"
