{-# LANGUAGE UndecidableInstances #-}

-- | The events of an invoice, as they are stored.
--
-- They are never rewritten, so nothing here can be renamed without keeping the stored
-- form as it is. @test/stored-events.json@ has one of each.
module Booking.Invoice.Event
  ( Event (..)
  , IssueDetails (..)
  , ReissueDetails (..)
  , RecordedEvent (..)
  ) where

import Booking.Invoice.Content
import Booking.Json
import Booking.Money
import Data.Aeson
import Data.Aeson.Types (Parser)
import Data.Text (Text)
import Data.Time (Day, UTCTime)
import GHC.Generics (Generic, Rep)

data Event
  = Drafted InvoiceContent
  | Saved InvoiceContent
  | Issued IssueDetails
  | Edited InvoiceContent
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
  , content :: InvoiceContent
  , taxes :: [LineTaxes]
  -- ^ For each line item, in the same order.
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Stored IssueDetails

data ReissueDetails = ReissueDetails
  { content :: InvoiceContent
  , taxes :: [LineTaxes]
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Stored ReissueDetails

-- | The content of an invoice was called its terms when the first events were stored.
newtype Stored a = Stored a

storedOptions :: Options
storedOptions = plainOptions {fieldLabelModifier = \case "content" -> "terms"; field -> field}

instance (Generic a, GToJSON' Value Zero (Rep a)) => ToJSON (Stored a) where
  toJSON (Stored a) = genericToJSON storedOptions a

instance (Generic a, GFromJSON Zero (Rep a)) => FromJSON (Stored a) where
  parseJSON v = Stored <$> (genericParseJSON storedOptions v :: Parser a)

-- | An event with the day it applies to and the moment we learned of it.
-- The two differ when something is entered late, and reports need both.
data RecordedEvent = RecordedEvent
  { on :: Day
  , recordedAt :: UTCTime
  , event :: Event
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Plain RecordedEvent
