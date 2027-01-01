-- | What happened to an invoice, for people to read. The events themselves stay
-- behind the API, so the way they are stored can change without breaking a client.
module Booking.Activity
  ( Activity (..)
  , ActivityKind (..)
  , PaymentEntry (..)
  , CreditNoteEntry (..)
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

data PaymentEntry = PaymentEntry {on :: Day, amount :: Money}
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain PaymentEntry

data CreditNoteEntry = CreditNoteEntry {on :: Day, amount :: Money, reason :: Text}
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain CreditNoteEntry

-- | By date. Something can be entered later than what came after it, and what happened
-- on the same day stays in the order of entry.
activity :: [RecordedEvent] -> [Activity]
activity = map describe . sortOn (.on)
 where
  describe r =
    let entry kind amount note = Activity {on = r.on, recordedAt = r.recordedAt, kind, amount, note}
     in case r.event of
          Event.Drafted _ -> entry DraftSaved Nothing Nothing
          Event.Saved _ -> entry DraftSaved Nothing Nothing
          Event.Issued _ -> entry Issued Nothing Nothing
          Event.Edited _ -> entry EditSaved Nothing Nothing
          Event.EditDiscarded -> entry EditDiscarded Nothing Nothing
          Event.Reissued _ -> entry Reissued Nothing Nothing
          Event.PaymentReceived amount -> entry PaymentReceived (Just amount) Nothing
          Event.Credited creditNote -> entry CreditNoteIssued (Just creditNote.amount) (Just creditNote.reason)
          Event.Voided reason -> entry Voided Nothing (Just reason)
