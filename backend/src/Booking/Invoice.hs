-- | An invoice as it is now, worked out from the events that happened to it.
--
-- 'Booking.Invoice.Decide.decide' checks a request against this state and turns it
-- into an event, and 'replay' turns the events back into the state. Nothing else
-- changes an invoice, so the history is always complete.
module Booking.Invoice
  ( module Booking.Invoice.Content
  , InvoiceId (..)
  , Invoice (..)
  , IssuedInvoice (..)
  , Dated (..)
  , issuedInvoice
  , replay
  , ReplayError (..)

    -- * Totals
  , netTotal
  , salesTaxTotal
  , grossTotal
  , paidOrCredited
  , outstanding
  , dueDate

    -- * By the end of a day
  , paidThrough
  , creditedThrough
  , netAfterCreditNotes
  , netAfterAllCreditNotes
  ) where

import Booking.Invoice.Content
import Booking.Invoice.Event (RecordedEvent (..))
import Booking.Invoice.Event qualified as Event
import Booking.Money
import Control.Monad (foldM)
import Data.Aeson (FromJSON, ToJSON)
import Data.Time (Day)
import Web.HttpApiData (FromHttpApiData)

newtype InvoiceId = InvoiceId Int
  deriving stock (Show)
  deriving newtype (Eq, Ord, ToJSON, FromJSON, FromHttpApiData)

data Invoice
  = -- | With the day it was last saved.
    Draft (Dated InvoiceContent)
  | Issued IssuedInvoice
  | Void IssuedInvoice
  deriving stock (Eq, Show)

-- | An invoice the customer has. 'content' is what it was last issued with.
data IssuedInvoice = IssuedInvoice
  { number :: InvoiceNumber
  , issuedOn :: Day
  , lastIssuedOn :: Day
  -- ^ The same day, or that of the latest reissue.
  , content :: InvoiceContent
  , taxes :: [LineTaxes]
  , pendingEdit :: Maybe (Dated InvoiceContent)
  , payments :: [Dated Money]
  , creditNotes :: [Dated CreditNote]
  }
  deriving stock (Eq, Show)

data Dated a = Dated {on :: Day, value :: a}
  deriving stock (Eq, Show)

-- | Only an issued invoice counts. A draft does not yet, and a void one no longer.
issuedInvoice :: Invoice -> Maybe IssuedInvoice
issuedInvoice = \case
  Issued invoice -> Just invoice
  _ -> Nothing

netTotal, salesTaxTotal, grossTotal, paidOrCredited, outstanding :: IssuedInvoice -> Money
netTotal invoice = lineItemsTotal invoice.content
salesTaxTotal invoice = totalTax invoice.taxes
grossTotal invoice = netTotal invoice <> salesTaxTotal invoice
paidOrCredited invoice = foldMap (.value) invoice.payments <> foldMap (.value.amount) invoice.creditNotes
outstanding invoice = grossTotal invoice `minus` paidOrCredited invoice

dueDate :: IssuedInvoice -> Day
dueDate invoice = dueOn invoice.issuedOn invoice.content

paidThrough, creditedThrough :: IssuedInvoice -> Day -> Money
paidThrough invoice day = mconcat [p.value | p <- invoice.payments, p.on <= day]
creditedThrough invoice day = mconcat [c.value.amount | c <- invoice.creditNotes, c.on <= day]

-- | The net total, less credit notes up to and including this day.
--
-- A credit note includes tax. It is split like the invoice itself.
netAfterCreditNotes :: IssuedInvoice -> Day -> Money
netAfterCreditNotes invoice day = netLess (creditedThrough invoice day) invoice

-- | The net total, less every credit note so far.
netAfterAllCreditNotes :: IssuedInvoice -> Money
netAfterAllCreditNotes invoice = netLess (foldMap (.value.amount) invoice.creditNotes) invoice

netLess :: Money -> IssuedInvoice -> Money
netLess credited invoice = netTotal invoice `minus` share (credited `ratioOf` grossTotal invoice) (netTotal invoice)

-- | The stored events do not form a possible history.
data ReplayError = ImpossibleEvent Int | NoEvents
  deriving stock (Eq, Show)

-- | Work out the current state from the events, oldest first.
replay :: [RecordedEvent] -> Either ReplayError Invoice
replay = \case
  [] -> Left NoEvents
  created : rest -> do
    start <- maybe (Left (ImpossibleEvent 0)) Right (begin created)
    foldM step start (zip [1 ..] rest)
 where
  begin recorded = case recorded.event of
    Event.Drafted content -> Just (Draft (Dated recorded.on content))
    _ -> Nothing
  step current (position, recorded) = maybe (Left (ImpossibleEvent position)) Right (apply current recorded)

apply :: Invoice -> RecordedEvent -> Maybe Invoice
apply current recorded = case (current, recorded.event) of
  (Draft _, Event.Saved content) -> Just (Draft (Dated recorded.on content))
  (Draft _, Event.Issued details) ->
    Just . Issued $
      IssuedInvoice
        { number = details.number
        , issuedOn = recorded.on
        , lastIssuedOn = recorded.on
        , content = details.content
        , taxes = details.taxes
        , pendingEdit = Nothing
        , payments = []
        , creditNotes = []
        }
  (Issued invoice, Event.Edited content) -> Just (Issued invoice {pendingEdit = Just (Dated recorded.on content)})
  (Issued invoice, Event.EditDiscarded) -> Just (Issued invoice {pendingEdit = Nothing})
  (Issued invoice, Event.Reissued details) ->
    Just (Issued invoice {content = details.content, taxes = details.taxes, pendingEdit = Nothing, lastIssuedOn = recorded.on})
  (Issued invoice, Event.PaymentReceived amount) -> Just (Issued invoice {payments = invoice.payments <> [Dated recorded.on amount]})
  (Issued invoice, Event.Credited creditNote) -> Just (Issued invoice {creditNotes = invoice.creditNotes <> [Dated recorded.on creditNote]})
  (Issued invoice, Event.Voided _) -> Just (Void invoice {pendingEdit = Nothing})
  _ -> Nothing
