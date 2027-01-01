-- | What an invoice says.
module Booking.Invoice.Content
  ( Terms (..)
  , Customer (..)
  , Line (..)
  , Work (..)
  , workStarts
  , lineItemsTotal
  , dueOn
  , InvoiceNumber (..)
  , invoiceNumber
  , CreditNote (..)
  , LineTax (..)
  , LineTaxes (..)
  , totalTax
  ) where

import Booking.Json
import Booking.Money
import Booking.Rules
import Data.Aeson (FromJSON (..), ToJSON, Value (..))
import Data.Aeson.KeyMap qualified as KeyMap
import Data.List.NonEmpty (NonEmpty)
import Data.Scientific (Scientific)
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Time (Day, addDays)
import Data.Time.Calendar (Year)
import GHC.Generics (Generic)

data Terms = Terms
  { customer :: Customer
  , work :: Work
  , lines :: NonEmpty Line
  , paymentDays :: Int
  -- ^ Payment is due this many days after the invoice is issued.
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Plain Terms

data Customer = Customer
  { name :: Text
  , region :: Region
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Plain Customer

data Line = Line
  { description :: Text
  , category :: Category
  , net :: Money
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Plain Line

-- | When the work is done: on one day, or evenly over a period, both ends included.
data Work = Work {from :: Day, to :: Day}
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Plain Work

workStarts :: Terms -> Day
workStarts terms = terms.work.from

lineItemsTotal :: Terms -> Money
lineItemsTotal terms = foldMap (.net) terms.lines

dueOn :: Day -> Terms -> Day
dueOn issued terms = addDays (fromIntegral terms.paymentDays) issued

newtype InvoiceNumber = InvoiceNumber Text
  deriving stock (Show)
  deriving newtype (Eq, Ord, ToJSON, FromJSON)

-- | Numbered from 1 within each year, like 2025-0001.
invoiceNumber :: Year -> Int -> InvoiceNumber
invoiceNumber year count = InvoiceNumber (shown year <> "-" <> Text.justifyRight 4 '0' (shown count))
 where
  shown :: (Show a) => a -> Text
  shown = Text.pack . show

-- | Lowers what an issued invoice comes to.
data CreditNote = CreditNote
  { amount :: Money
  -- ^ Including tax.
  , reason :: Text
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Plain CreditNote

-- | The sales taxes on one line, fixed when the invoice was issued.
newtype LineTaxes = LineTaxes [LineTax]
  deriving stock (Eq, Show)
  deriving newtype (ToJSON)

-- | Events are never rewritten, so the form in which the first version stored
-- them has to stay readable: one tax for each line, without a name.
instance FromJSON LineTaxes where
  parseJSON = \case
    Object one -> LineTaxes . pure <$> parseJSON (Object (KeyMap.insertWith (\_ named -> named) "name" "Sales tax" one))
    taxes -> LineTaxes <$> parseJSON taxes

totalTax :: [LineTaxes] -> Money
totalTax perLine = foldMap (.amount) (concat [taxes | LineTaxes taxes <- perLine])

data LineTax = LineTax
  { name :: Text
  , basisPoints :: Scientific
  , amount :: Money
  , decidedOn :: Day
  , citation :: Citation
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Plain LineTax
