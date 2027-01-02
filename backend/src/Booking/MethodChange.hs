-- | What happens when a company changes its method: the adjustment, and the
-- installments in which it counts.
module Booking.MethodChange
  ( MethodChange (..)
  , Installment (..)
  , ScheduledInstallment (..)
  , changeMethod
  , installmentsAfter
  ) where

import Booking.Calendar
import Booking.Invoice
import Booking.Json
import Booking.Money
import Booking.Recognition
import Booking.Rules
import Data.Aeson (ToJSON)
import Data.Foldable (fold)
import Data.Function (on)
import Data.List (partition)
import Data.List.NonEmpty (NonEmpty (..), groupBy)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Time.Calendar (Year)
import GHC.Generics (Generic)

data MethodChange key = MethodChange
  { year :: Year
  -- ^ The first year with the new method.
  , previousMethod :: Method
  , newMethod :: Method
  , adjustment :: Money
  , adjustmentByInvoice :: Map key Money
  , schedule :: [(Year, Money)]
  -- ^ How much of the adjustment is due in which year.
  , citation :: Citation
  }
  deriving stock (Eq, Show)

-- | The part of an adjustment that counts in one year.
data Installment = Installment
  { changedIn :: Year
  , part :: Int
  , parts :: Int
  , amount :: Money
  , acceleratedBy :: Maybe Citation
  -- ^ Why this part and all later ones count now, if they do.
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain Installment

-- | An installment that has not counted yet, and when it is due.
data ScheduledInstallment = ScheduledInstallment
  { due :: Year
  , changedTo :: Method
  , installment :: Installment
  }

-- | Change from one method to another at the start of this year.
--
-- The adjustment is what the new method would have recognized by the end of last year,
-- less what was recognized. Without it, an invoice could be missed or counted twice.
changeMethod :: (Ord key) => MethodChangeRule -> Year -> Method -> Method -> Map key IssuedInvoice -> Map key Money -> MethodChange key
changeMethod rule year previousMethod newMethod invoices recognized =
  MethodChange
    { year
    , previousMethod
    , newMethod
    , adjustment
    , adjustmentByInvoice
    , schedule = if adjustment == mempty then [] else zip [year ..] (spreadEvenly parts adjustment)
    , citation = rule.citation
    }
 where
  lastDay = yearEnd (year - 1)
  adjustmentByInvoice = Map.filter (/= mempty) (Map.mapWithKey difference invoices)
  difference key invoice = recognizedThrough newMethod invoice lastDay `minus` Map.findWithDefault mempty key recognized
  adjustment = fold adjustmentByInvoice
  parts
    | adjustment > mempty = rule.increaseOverYears
    | otherwise = rule.decreaseOverYears

-- | All installments that are still to come after this change: its own, then those of
-- earlier changes.
installmentsAfter :: MethodChangeRule -> MethodChange key -> [ScheduledInstallment] -> [ScheduledInstallment]
installmentsAfter rule change earlier = own <> case rule.restDueOnReturnToCash of
  Just citation | change.newMethod == Cash -> accelerate change.year citation earlier
  _ -> earlier
 where
  parts = length change.schedule
  own =
    [ ScheduledInstallment {due, changedTo = change.newMethod, installment = Installment {changedIn = change.year, part, parts, amount, acceleratedBy = Nothing}}
    | (part, (due, amount)) <- zip [1 ..] change.schedule
    ]

-- | Back on cash, all that is left of an earlier change to accrual counts at once.
accelerate :: Year -> Citation -> [ScheduledInstallment] -> [ScheduledInstallment]
accelerate year citation scheduled = ofCash <> map together (groupBy ((==) `on` (.installment.changedIn)) ofAccrual)
 where
  (ofCash, ofAccrual) = partition ((== Cash) . (.changedTo)) scheduled
  together = \case
    next :| [] -> next
    next :| rest ->
      let Installment {changedIn, part, parts} = next.installment
          amount = foldMap (.installment.amount) (next : rest)
       in next {due = year, installment = Installment {changedIn, part, parts, amount, acceleratedBy = Just citation}}
