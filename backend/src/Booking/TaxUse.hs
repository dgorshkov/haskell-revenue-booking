-- | Which invoices a sales tax rule was used on.
module Booking.TaxUse
  ( RuleUse (..)
  , TaxedLine (..)
  , usesOfSalesTax
  ) where

import Booking.Invoice
import Booking.Json
import Booking.Money
import Booking.Report (InvoiceId)
import Booking.Rules
import Data.Aeson (ToJSON)
import Data.Text (Text)
import Data.Time (Day)
import GHC.Generics (Generic)

data RuleUse = RuleUse
  { rule :: SalesTaxRule
  , tax :: Money
  -- ^ Charged on all of these lines together.
  , lines :: [TaxedLine]
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain RuleUse

-- | One line of an invoice, with the rate that the rule gave it.
data TaxedLine = TaxedLine
  { invoice :: InvoiceId
  , number :: InvoiceNumber
  , customer :: Text
  , decidedOn :: Day
  , net :: Money
  , basisPoints :: Integer
  , tax :: Money
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain TaxedLine

-- | Every sales tax rule of one year, with the lines it was used on.
usesOfSalesTax :: RuleSet -> [(InvoiceId, LiveInvoice)] -> [RuleUse]
usesOfSalesTax = error "not written yet"
