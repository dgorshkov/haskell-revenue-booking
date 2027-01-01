-- | Which invoices a sales tax rule was used on.
module Booking.SalesTaxByRule
  ( SalesTaxByRule (..)
  , TaxedLineItem (..)
  , salesTaxByRule
  ) where

import Booking.Calendar
import Booking.Invoice
import Booking.Json
import Booking.Money
import Booking.Rules
import Data.Aeson (ToJSON)
import Data.Foldable (toList)
import Data.Scientific (Scientific)
import Data.Text (Text)
import Data.Time (Day)
import GHC.Generics (Generic)

data SalesTaxByRule = SalesTaxByRule
  { rule :: SalesTaxRule
  , tax :: Money
  -- ^ Charged on all of these line items together.
  , lineItems :: [TaxedLineItem]
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain SalesTaxByRule

-- | One line item of an invoice, with the tax that the rule put on it.
data TaxedLineItem = TaxedLineItem
  { invoice :: InvoiceId
  , number :: InvoiceNumber
  , customer :: Text
  , decidedOn :: Day
  , net :: Money
  , basisPoints :: Scientific
  , tax :: Money
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain TaxedLineItem

-- | Every sales tax rule of one year, with the line items it was used on.
salesTaxByRule :: RuleSet -> [(InvoiceId, IssuedInvoice)] -> [SalesTaxByRule]
salesTaxByRule rules invoices = map forRule rules.salesTax
 where
  forRule rule = SalesTaxByRule {rule, tax = foldMap (.tax) lineItems, lineItems}
   where
    lineItems = [taxed | (region, category, name, taxed) <- decidedThisYear, region == rule.region, category == rule.category, name == rule.name]

  decidedThisYear =
    [ (invoice.content.customer.region, lineItem.category, tax.name, taxedLineItem invoiceId invoice lineItem tax)
    | (invoiceId, invoice) <- invoices
    , (lineItem, LineTaxes taxes) <- zip (toList invoice.content.lines) invoice.taxes
    , tax <- taxes
    , yearOf tax.decidedOn == rules.year
    ]

  taxedLineItem invoiceId invoice lineItem tax =
    TaxedLineItem
      { invoice = invoiceId
      , number = invoice.number
      , customer = invoice.content.customer.name
      , decidedOn = tax.decidedOn
      , net = lineItem.net
      , basisPoints = tax.basisPoints
      , tax = tax.amount
      }
