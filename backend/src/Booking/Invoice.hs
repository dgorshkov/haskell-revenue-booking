-- | An invoice as it is now, worked out from the events that happened to it.
--
-- 'Booking.Invoice.Decide.decide' checks a request against this state and turns it
-- into an event, and 'replay' turns the events back into the state. Nothing else
-- changes an invoice, so the history is always complete.
module Booking.Invoice
  ( module Booking.Invoice.Content
  , InvoiceId (..)
  , Invoice (..)
  , LiveInvoice (..)
  , Dated (..)
  , replay
  , ReplayError (..)

    -- * Amounts
  , net
  , tax
  , gross
  , settled
  , outstanding
  , dueDate

    -- * Amounts by the end of a day
  , paidBy
  , creditedBy
  , priceAfterCredits
  ) where

import Booking.Invoice.Content
import Booking.Invoice.Event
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
    Draft (Dated Terms)
  | Live LiveInvoice
  | Void LiveInvoice
  deriving stock (Eq, Show)

-- | An invoice the customer has. 'terms' are those of the latest issued version.
data LiveInvoice = LiveInvoice
  { number :: InvoiceNumber
  , issuedOn :: Day
  , revision :: Int
  , versionOn :: Day
  -- ^ The day the latest version was issued.
  , terms :: Terms
  , taxes :: [LineTaxes]
  , pendingEdit :: Maybe (Dated Terms)
  , payments :: [Dated Money]
  , credits :: [Dated Money]
  }
  deriving stock (Eq, Show)

data Dated a = Dated {on :: Day, value :: a}
  deriving stock (Eq, Show)

net, tax, gross, settled, outstanding :: LiveInvoice -> Money
net invoice = netTotal invoice.terms
tax invoice = totalTax invoice.taxes
gross invoice = net invoice <> tax invoice
settled invoice = foldMap (.value) (invoice.payments <> invoice.credits)
outstanding invoice = gross invoice `minus` settled invoice

dueDate :: LiveInvoice -> Day
dueDate invoice = dueOn invoice.issuedOn invoice.terms

paidBy, creditedBy :: LiveInvoice -> Day -> Money
paidBy i d = mconcat [p.value | p <- i.payments, p.on <= d]
creditedBy i d = mconcat [c.value | c <- i.credits, c.on <= d]

-- | The price without tax, less credits given up to and including this day.
--
-- A credit is an amount with tax. It is split like the invoice itself.
priceAfterCredits :: LiveInvoice -> Day -> Money
priceAfterCredits i d = net i `minus` share (creditedBy i d `ratioOf` gross i) (net i)

-- | The stored events do not form a possible history.
data ReplayError = ImpossibleEvent Int | NoEvents
  deriving stock (Eq, Show)

-- | Work out the current state from the events, oldest first.
replay :: [Recorded] -> Either ReplayError Invoice
replay = \case
  [] -> Left NoEvents
  created : rest -> do
    start <- maybe (Left (ImpossibleEvent 0)) Right (begin created)
    foldM step start (zip [1 ..] rest)
 where
  begin r = case r.event of
    Drafted terms -> Just (Draft (Dated r.on terms))
    _ -> Nothing
  step invoice (position, r) = maybe (Left (ImpossibleEvent position)) Right (apply invoice r)

apply :: Invoice -> Recorded -> Maybe Invoice
apply invoice r = case (invoice, r.event) of
  (Draft _, Saved terms) -> Just (Draft (Dated r.on terms))
  (Draft _, Issued as) ->
    Just . Live $
      LiveInvoice
        { number = as.number
        , issuedOn = r.on
        , revision = 1
        , versionOn = r.on
        , terms = as.terms
        , taxes = as.taxes
        , pendingEdit = Nothing
        , payments = []
        , credits = []
        }
  (Live i, Edited terms) -> Just (Live i {pendingEdit = Just (Dated r.on terms)})
  (Live i, EditDiscarded) -> Just (Live i {pendingEdit = Nothing})
  (Live i, Reissued as) ->
    Just (Live i {terms = as.terms, taxes = as.taxes, pendingEdit = Nothing, revision = i.revision + 1, versionOn = r.on})
  (Live i, PaymentReceived amount) -> Just (Live i {payments = i.payments <> [Dated r.on amount]})
  (Live i, Credited credit) -> Just (Live i {credits = i.credits <> [Dated r.on credit.amount]})
  (Live i, Voided _) -> Just (Void i {pendingEdit = Nothing})
  _ -> Nothing
