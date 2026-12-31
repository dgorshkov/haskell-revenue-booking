-- | Which invoices a sales tax rule was used on.
module Booking.TaxUse
  ( RuleUse (..)
  , TaxedLine (..)
  , usesOfSalesTax
  ) where

import Booking.Invoice hiding (net, tax)
import Booking.Json
import Booking.Money
import Booking.Report (InvoiceId)
import Booking.Rules
import Data.Aeson (ToJSON)
import Data.Foldable (toList)
import Data.Text (Text)
import Data.Time (Day)
import GHC.Generics (Generic)
import Prelude hiding (lines)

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
usesOfSalesTax rules invoices = map use rules.salesTax
 where
  use rule = RuleUse {rule, tax = foldMap (.tax) lines, lines}
   where
    lines = [taxed | (region, category, taxed) <- decidedThisYear, region == rule.region, category == rule.category]

  decidedThisYear =
    [ (i.terms.customer.region, line.category, taxedLine key i line tax)
    | (key, i) <- invoices
    , (line, tax) <- zip (toList i.terms.lines) i.taxes
    , yearOf tax.decidedOn == rules.year
    ]

  taxedLine invoice i line tax =
    TaxedLine
      { invoice
      , number = i.number
      , customer = i.terms.customer.name
      , decidedOn = tax.decidedOn
      , net = line.net
      , basisPoints = tax.basisPoints
      , tax = tax.amount
      }
