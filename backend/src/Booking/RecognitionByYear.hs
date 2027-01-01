-- | In which years one invoice counts, whichever method the company uses.
module Booking.RecognitionByYear
  ( ByMethod (..)
  , Spread (..)
  , YearAmount (..)
  , recognitionByMethod
  ) where

import Booking.Calendar
import Booking.Invoice
import Booking.Json
import Booking.Money
import Booking.Recognition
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

recognitionByMethod :: Timing -> IssuedInvoice -> ByMethod
recognitionByMethod timing invoice = ByMethod {cash = forMethod Cash, accrual = forMethod (Accrual timing)}
 where
  forMethod method = Spread {years, waiting = net `minus` foldMap (.amount) years}
   where
    years = [YearAmount year amount | (year, amount) <- Map.toList totals, amount /= mempty]
    totals = Map.fromListWith (<>) [(yearOf e.on, e.amount) | e <- revenueEntries method invoice]
  net = netAfterCreditNotes invoice (maximum (invoice.issuedOn : map (.on) invoice.creditNotes))
