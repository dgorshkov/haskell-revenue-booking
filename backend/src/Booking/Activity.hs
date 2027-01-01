-- | What happened to an invoice, for people to read. The events themselves stay
-- behind the API, so the way they are stored can change without breaking a client.
module Booking.Activity
  ( Activity (..)
  , What (..)
  , Payment (..)
  , CreditNote (..)
  , activity
  , paymentsIn
  , creditsIn
  ) where

import Booking.Invoice.Content (Credit (..))
import Booking.Invoice.Event (Recorded (..))
import Booking.Invoice.Event qualified as Invoice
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
activity :: [Recorded] -> [Activity]
activity = map describe . sortOn (.on)
 where
  describe r =
    let entry what amount note = Activity {on = r.on, recordedAt = r.recordedAt, what, amount, note}
     in case r.event of
          Invoice.Drafted _ -> entry DraftSaved Nothing Nothing
          Invoice.Saved _ -> entry DraftSaved Nothing Nothing
          Invoice.Issued _ -> entry Sent Nothing Nothing
          Invoice.Edited _ -> entry ChangeSaved Nothing Nothing
          Invoice.EditDiscarded -> entry ChangeDiscarded Nothing Nothing
          Invoice.Reissued _ -> entry SentAgain Nothing Nothing
          Invoice.PaymentReceived amount -> entry Paid (Just amount) Nothing
          Invoice.Credited credit -> entry Credited (Just credit.amount) (Just credit.reason)
          Invoice.Voided reason -> entry Voided Nothing (Just reason)

paymentsIn :: [Recorded] -> [Payment]
paymentsIn history = [Payment r.on amount | r <- history, Invoice.PaymentReceived amount <- [r.event]]

creditsIn :: [Recorded] -> [CreditNote]
creditsIn history = [CreditNote r.on credit.amount credit.reason | r <- history, Invoice.Credited credit <- [r.event]]
