-- | Invoices that are not recognized in the year they were issued in, or not only.
module Booking.CrossYear
  ( CrossYearInvoice (..)
  , Awaiting (..)
  , crossYearInvoices
  ) where

import Booking.Books
import Booking.Calendar
import Booking.Invoice hiding (netAfterCreditNotes)
import Booking.Invoice qualified as Invoice
import Booking.Json
import Booking.MethodChange
import Booking.MethodDecision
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
data CrossYearInvoice = CrossYearInvoice
  { invoiceId :: InvoiceId
  , number :: InvoiceNumber
  , customer :: Text
  , issuedOn :: Day
  , netAfterCreditNotes :: Money
  -- ^ By the end of this year.
  , recognizedBefore :: Money
  -- ^ In earlier years, with their adjustments.
  , recognizedThisYear :: Money
  , adjustedThisYear :: Money
  -- ^ Moved into the adjustment by this year's method change.
  , unrecognized :: Money
  , awaiting :: Maybe Awaiting
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain CrossYearInvoice

-- | What has to happen before the rest is recognized.
data Awaiting = AwaitingPayment | AwaitingWork
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain Awaiting

-- | Those with something in this year, on either side: issued in it and not fully
-- recognized, or issued earlier and recognized or adjusted now.
crossYearInvoices :: Map InvoiceId IssuedInvoice -> YearBooks InvoiceId -> [YearBooks InvoiceId] -> [CrossYearInvoice]
crossYearInvoices invoices thisYear earlierYears = mapMaybe (uncurry crossYearInvoice) (Map.toList invoices)
 where
  recognizedInYear = recognizedByInvoice thisYear.entries
  adjustedInYear = adjustedByInvoice thisYear
  recognizedInEarlierYears = Map.unionsWith (<>) (concat [[recognizedByInvoice books.entries, adjustedByInvoice books] | books <- earlierYears])
  adjustedByInvoice books = foldMap (.adjustmentByInvoice) books.methodChange

  crossYearInvoice invoiceId invoice
    | yearOf invoice.issuedOn == thisYear.year && recognizedThisYear /= netAfterCreditNotes = Just row
    | yearOf invoice.issuedOn /= thisYear.year && any (/= mempty) [recognizedThisYear, adjustedThisYear] = Just row
    | otherwise = Nothing
   where
    amountIn = Map.findWithDefault mempty invoiceId
    recognizedBefore = amountIn recognizedInEarlierYears
    recognizedThisYear = amountIn recognizedInYear
    adjustedThisYear = amountIn adjustedInYear
    netAfterCreditNotes = Invoice.netAfterCreditNotes invoice (yearEnd thisYear.year)
    unrecognized = netAfterCreditNotes `minus` (recognizedBefore <> recognizedThisYear <> adjustedThisYear)
    row =
      CrossYearInvoice
        { invoiceId
        , number = invoice.number
        , customer = invoice.content.customer.name
        , issuedOn = invoice.issuedOn
        , netAfterCreditNotes
        , recognizedBefore
        , recognizedThisYear
        , adjustedThisYear
        , unrecognized
        , awaiting = if unrecognized == mempty then Nothing else Just awaited
        }

  awaited = case thisYear.decision.method of
    Cash -> AwaitingPayment
    Accrual _ -> AwaitingWork
