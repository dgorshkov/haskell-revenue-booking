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

netTotal, salesTaxTotal, grossTotal, paidOrCredited, outstanding :: IssuedInvoice -> Money
netTotal invoice = lineItemsTotal invoice.content
salesTaxTotal invoice = totalTax invoice.taxes
grossTotal invoice = netTotal invoice <> salesTaxTotal invoice
paidOrCredited invoice = foldMap (.value) invoice.payments <> foldMap (.value.amount) invoice.creditNotes
outstanding invoice = grossTotal invoice `minus` paidOrCredited invoice

dueDate :: IssuedInvoice -> Day
dueDate invoice = dueOn invoice.issuedOn invoice.content

paidThrough, creditedThrough :: IssuedInvoice -> Day -> Money
paidThrough i d = mconcat [p.value | p <- i.payments, p.on <= d]
creditedThrough i d = mconcat [c.value.amount | c <- i.creditNotes, c.on <= d]

-- | The net total, less credit notes up to and including this day.
--
-- A credit note includes tax. It is split like the invoice itself.
netAfterCreditNotes :: IssuedInvoice -> Day -> Money
netAfterCreditNotes i d = netTotal i `minus` share (creditedThrough i d `ratioOf` grossTotal i) (netTotal i)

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
  begin r = case r.event of
    Event.Drafted content -> Just (Draft (Dated r.on content))
    _ -> Nothing
  step invoice (position, r) = maybe (Left (ImpossibleEvent position)) Right (apply invoice r)

apply :: Invoice -> RecordedEvent -> Maybe Invoice
apply invoice r = case (invoice, r.event) of
  (Draft _, Event.Saved content) -> Just (Draft (Dated r.on content))
  (Draft _, Event.Issued as) ->
    Just . Issued $
      IssuedInvoice
        { number = as.number
        , issuedOn = r.on
        , lastIssuedOn = r.on
        , content = as.content
        , taxes = as.taxes
        , pendingEdit = Nothing
        , payments = []
        , creditNotes = []
        }
  (Issued i, Event.Edited content) -> Just (Issued i {pendingEdit = Just (Dated r.on content)})
  (Issued i, Event.EditDiscarded) -> Just (Issued i {pendingEdit = Nothing})
  (Issued i, Event.Reissued as) ->
    Just (Issued i {content = as.content, taxes = as.taxes, pendingEdit = Nothing, lastIssuedOn = r.on})
  (Issued i, Event.PaymentReceived amount) -> Just (Issued i {payments = i.payments <> [Dated r.on amount]})
  (Issued i, Event.Credited creditNote) -> Just (Issued i {creditNotes = i.creditNotes <> [Dated r.on creditNote]})
  (Issued i, Event.Voided _) -> Just (Void i {pendingEdit = Nothing})
  _ -> Nothing
