-- | What happened to an invoice, for people to read. The events themselves stay
-- behind the API, so the way they are stored can change without breaking a client.
module Booking.Activity
  ( Activity (..)
  , ActivityKind (..)
  , DatedPayment (..)
  , DatedCreditNote (..)
  , activity
  ) where

import Booking.Invoice.Content qualified as Content
import Booking.Invoice.Event (RecordedEvent (..))
import Booking.Invoice.Event qualified as Event
import Booking.Json
import Booking.Money
import Data.Aeson (ToJSON)
import Data.List (sortOn)
import Data.Text (Text)
import Data.Time (Day, UTCTime)
import GHC.Generics (Generic)

data Activity = Activity
  { on :: Day
  , recordedAt :: UTCTime
  , kind :: ActivityKind
  , amount :: Maybe Money
  , note :: Maybe Text
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain Activity

data ActivityKind = DraftSaved | Issued | EditSaved | EditDiscarded | Reissued | PaymentReceived | CreditNoteIssued | Voided
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain ActivityKind

data DatedPayment = DatedPayment {on :: Day, amount :: Money}
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain DatedPayment

data DatedCreditNote = DatedCreditNote {on :: Day, amount :: Money, reason :: Text}
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain DatedCreditNote

-- | By date. Something can be entered later than what came after it, and what happened
-- on the same day stays in the order of entry.
activity :: [RecordedEvent] -> [Activity]
activity = map describe . sortOn (.on)
 where
  describe recorded =
    let happened kind amount note = Activity {on = recorded.on, recordedAt = recorded.recordedAt, kind, amount, note}
     in case recorded.event of
          Event.Drafted _ -> happened DraftSaved Nothing Nothing
          Event.Saved _ -> happened DraftSaved Nothing Nothing
          Event.Issued _ -> happened Issued Nothing Nothing
          Event.Edited _ -> happened EditSaved Nothing Nothing
          Event.EditDiscarded -> happened EditDiscarded Nothing Nothing
          Event.Reissued _ -> happened Reissued Nothing Nothing
          Event.PaymentReceived amount -> happened PaymentReceived (Just amount) Nothing
          Event.Credited creditNote -> happened CreditNoteIssued (Just creditNote.amount) (Just creditNote.reason)
          Event.Voided reason -> happened Voided Nothing (Just reason)
