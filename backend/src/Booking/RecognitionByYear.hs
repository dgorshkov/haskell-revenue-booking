-- | In which years one invoice is recognized, under each method.
module Booking.RecognitionByYear
  ( RecognitionByMethod (..)
  , RecognitionByYear (..)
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

data RecognitionByMethod = RecognitionByMethod {cash :: RecognitionByYear, accrual :: RecognitionByYear}
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain RecognitionByMethod

data RecognitionByYear = RecognitionByYear
  { years :: [YearAmount]
  , awaitingPayment :: Money
  -- ^ What is not recognized in any year yet, because it has not been paid.
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain RecognitionByYear

data YearAmount = YearAmount {year :: Year, amount :: Money}
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain YearAmount

recognitionByMethod :: PrepaymentTreatment -> IssuedInvoice -> RecognitionByMethod
recognitionByMethod treatment invoice = RecognitionByMethod {cash = forMethod Cash, accrual = forMethod (Accrual treatment)}
 where
  forMethod method = RecognitionByYear {years, awaitingPayment = net `minus` foldMap (.amount) years}
   where
    years = [YearAmount year amount | (year, amount) <- Map.toList totals, amount /= mempty]
    totals = Map.fromListWith (<>) [(yearOf entry.on, entry.amount) | entry <- revenueEntries method invoice]
  net = netAfterCreditNotes invoice (maximum (invoice.issuedOn : map (.on) invoice.creditNotes))
