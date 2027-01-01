-- | What happened to an invoice, for people to read. The events themselves stay
-- behind the API, so the way they are stored can change without breaking a client.
module Booking.Activity
  ( Activity (..)
  , What (..)
  , Payment (..)
  , CreditNote (..)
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
  , what :: What
  , amount :: Maybe Money
  , note :: Maybe Text
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain Activity

data What = DraftSaved | Sent | ChangeSaved | ChangeDiscarded | SentAgain | Paid | Credited | Voided
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain What

data Payment = Payment {on :: Day, amount :: Money}
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain Payment

data CreditNote = CreditNote {on :: Day, amount :: Money, reason :: Text}
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain CreditNote

-- | By date. Something can be entered later than what came after it, and what happened
-- on the same day stays in the order of entry.
activity :: [RecordedEvent] -> [Activity]
activity = map describe . sortOn (.on)
 where
  describe r =
    let entry what amount note = Activity {on = r.on, recordedAt = r.recordedAt, what, amount, note}
     in case r.event of
          Event.Drafted _ -> entry DraftSaved Nothing Nothing
          Event.Saved _ -> entry DraftSaved Nothing Nothing
          Event.Issued _ -> entry Sent Nothing Nothing
          Event.Edited _ -> entry ChangeSaved Nothing Nothing
          Event.EditDiscarded -> entry ChangeDiscarded Nothing Nothing
          Event.Reissued _ -> entry SentAgain Nothing Nothing
          Event.PaymentReceived amount -> entry Paid (Just amount) Nothing
          Event.Credited creditNote -> entry Credited (Just creditNote.amount) (Just creditNote.reason)
          Event.Voided reason -> entry Voided Nothing (Just reason)
