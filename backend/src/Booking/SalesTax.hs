-- | Sales tax by place, product and date.
module Booking.SalesTax (salesTaxFor, taxCharged) where

import Booking.Invoice
import Booking.Money
import Booking.Recognition (priceAfterCredits)
import Booking.Rules
import Data.Foldable (find, toList)
import Data.Set qualified as Set
import Data.Time (Day)

-- | The tax on each line of an invoice issued on this day.
--
-- A place and product without a rule is an error. An invoice that is known to be
-- untaxed has a rule that says 0%.
salesTaxFor :: RuleBook -> Jurisdiction -> Day -> Terms -> Either RuleError [LineTaxes]
salesTaxFor book place issuedOn terms = traverse taxOnLine (toList terms.lines)
 where
  taxOnLine line = do
    -- The rule in force when the service starts says which date decides.
    rule <- ruleOn (workStarts terms) line.category
    let decidedOn = case rule.decidedBy of
          ServiceStart -> workStarts terms
          PaymentDue -> dueOn issuedOn terms
          InvoiceDate -> workStarts terms
    ruleThen <- ruleOn decidedOn line.category
    period <-
      maybe (Left (missing decidedOn line.category)) Right $
        find (\p -> p.from <= decidedOn && decidedOn <= p.to) ruleThen.rates
    pure $
      LineTaxes
        [ LineTax
            { name = ruleThen.name
            , basisPoints = period.basisPoints
            , amount = share (toRational period.basisPoints / 10000) line.net
            , decidedOn
            , citation = ruleThen.citation
            }
        ]

  ruleOn date category = do
    rules <- rulesFor book place (yearOf date)
    maybe (Left (missing date category)) Right $
      find (\r -> r.region == terms.customer.region && r.category == category) rules.salesTax

  missing date category = NoSalesTaxRule terms.customer.region category (yearOf date)

-- | The tax charged on an invoice by day: all of it when the invoice is issued,
-- less the tax in each credit on the day it is given.
taxCharged :: LiveInvoice -> [(Day, Money)]
taxCharged i = zip (i.issuedOn : creditDays) (zipWith minus totals (mempty : totals))
 where
  creditDays = Set.toAscList (Set.fromList (map (.on) i.credits))
  totals = tax i : map taxAfterCredits creditDays
  taxAfterCredits d =
    (gross i `minus` foldMap (.value) (filter ((<= d) . (.on)) i.credits)) `minus` priceAfterCredits i d
