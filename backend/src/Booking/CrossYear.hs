-- | Invoices that are not recognized in the year they were issued in, or not only.
module Booking.CrossYear
  ( Crossing (..)
  , Awaiting (..)
  , crossYearInvoices
  ) where

import Booking.Books
import Booking.Calendar
import Booking.Invoice
import Booking.Json
import Booking.Money
import Booking.Recognition
import Data.Aeson (ToJSON)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Maybe (mapMaybe)
import Data.Text (Text)
import Data.Time (Day)
import GHC.Generics (Generic)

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

-- | Those with something in this year, on either side: issued in it and not fully
-- recognized, or issued earlier and recognized or adjusted now.
crossYearInvoices :: Map InvoiceId IssuedInvoice -> YearBooks InvoiceId -> [YearBooks InvoiceId] -> [Crossing]
crossYearInvoices invoices this earlier = mapMaybe (uncurry crossing) (Map.toList invoices)
 where
  recognizedInThis = recognizedByInvoice this.entries
  adjustedInThis = adjustedByInvoice this
  recognizedInEarlier = Map.unionsWith (<>) (concat [[recognizedByInvoice books.entries, adjustedByInvoice books] | books <- earlier])
  adjustedByInvoice books = foldMap (.perInvoice) books.methodChange

  crossing invoice i
    | yearOf i.issuedOn == this.year && here /= price = Just row
    | yearOf i.issuedOn /= this.year && any (/= mempty) [here, adjusted] = Just row
    | otherwise = Nothing
   where
    amountIn = Map.findWithDefault mempty invoice
    before = amountIn recognizedInEarlier
    here = amountIn recognizedInThis
    adjusted = amountIn adjustedInThis
    price = netAfterCreditNotes i (yearEnd this.year)
    remaining = price `minus` (before <> here <> adjusted)
    row =
      Crossing
        { invoice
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
