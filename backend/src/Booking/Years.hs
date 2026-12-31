-- | In which years one invoice counts, whichever method the company uses.
module Booking.Years
  ( ByMethod (..)
  , Spread (..)
  , YearAmount (..)
  , byMethod
  ) where

import Booking.Invoice
import Booking.Json
import Booking.Money
import Booking.Recognition
import Booking.Rules (yearOf)
import Data.Aeson (ToJSON)
import Data.Map.Strict qualified as Map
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

-- | The company's choice about prepayments decides how accrual works.
byMethod :: Prepayments -> LiveInvoice -> ByMethod
byMethod prepayments invoice = ByMethod {cash = spread Cash, accrual = spread (Accrual prepayments)}
 where
  spread method = Spread {years, waiting = price `minus` foldMap (.amount) years}
   where
    years = [YearAmount year amount | (year, amount) <- Map.toList totals, amount /= mempty]
    totals = Map.fromListWith (<>) [(yearOf b.on, b.amount) | b <- bookings method invoice]
  price = priceAfterCredits invoice (maximum (invoice.issuedOn : map (.on) invoice.credits))
