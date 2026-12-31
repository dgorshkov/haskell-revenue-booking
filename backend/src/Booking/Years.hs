-- | In which years one invoice counts, whichever method the company uses.
module Booking.Years
  ( ByMethod (..)
  , Spread (..)
  , YearAmount (..)
  , byMethod
  ) where

import Booking.Invoice (LiveInvoice)
import Booking.Json
import Booking.Money
import Booking.Recognition
import Data.Aeson (ToJSON)
import Data.Time.Calendar (Year)
import GHC.Generics (Generic)

data ByMethod = ByMethod {cash :: Spread, accrual :: Spread}
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain ByMethod

data Spread = Spread
  { years :: [YearAmount]
  , waiting :: Money
  -- ^ What does not count in any year yet, because it has not been paid.
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain Spread

data YearAmount = YearAmount {year :: Year, amount :: Money}
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain YearAmount

byMethod :: Prepayments -> LiveInvoice -> ByMethod
byMethod = error "not written yet"
