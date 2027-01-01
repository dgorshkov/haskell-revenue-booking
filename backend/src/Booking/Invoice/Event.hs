-- | The events of an invoice, as they are stored.
--
-- They are never rewritten, so nothing here can be renamed without reading the old
-- form as well. @test/stored-events.json@ has one of each.
module Booking.Invoice.Event
  ( Event (..)
  , IssueDetails (..)
  , ReissueDetails (..)
  , RecordedEvent (..)
  ) where

import Booking.Invoice.Content
import Booking.Json
import Booking.Money
import Data.Aeson (FromJSON, ToJSON)
import Data.Text (Text)
import Data.Time (Day, UTCTime)
import GHC.Generics (Generic)

data Event
  = Drafted Terms
  | Saved Terms
  | Issued IssueDetails
  | Edited Terms
  | -- | The pending edit will not be issued.
    EditDiscarded
  | Reissued ReissueDetails
  | PaymentReceived Money
  | Credited CreditNote
  | Voided Text
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Tagged Event

data IssueDetails = IssueDetails
  { number :: InvoiceNumber
  , terms :: Terms
  , taxes :: [LineTaxes]
  -- ^ For each line, in the same order.
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Plain IssueDetails

data ReissueDetails = ReissueDetails
  { terms :: Terms
  , taxes :: [LineTaxes]
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Plain ReissueDetails

-- | An event with the day it applies to and the moment we learned of it.
-- The two differ when something is entered late, and reports need both.
data RecordedEvent = RecordedEvent
  { on :: Day
  , recordedAt :: UTCTime
  , event :: Event
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Plain RecordedEvent
