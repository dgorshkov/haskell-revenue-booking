-- | Sales tax by place, product and date.
module Booking.SalesTax (salesTaxFor) where

import Booking.Invoice
import Booking.Money
import Booking.Rules
import Data.Foldable (find, toList)
import Data.Time (Day)

-- | The tax on each line of an invoice issued on this day.
--
-- A place and product without a rule is an error. An invoice that is known to be
-- untaxed has a rule that says 0%.
salesTaxFor :: RuleBook -> Jurisdiction -> Day -> Terms -> Either RuleError [LineTax]
salesTaxFor book place issuedOn terms = traverse taxOnLine (toList terms.lines)
 where
  taxOnLine line = do
    -- The rule in force when the service starts says which date decides.
    rule <- ruleOn (workStarts terms) line.category
    let decidedOn = case rule.decidedBy of
          ServiceStart -> workStarts terms
          PaymentDue -> dueOn issuedOn terms
    ruleThen <- ruleOn decidedOn line.category
    period <-
      maybe (Left (missing decidedOn line.category)) Right $
        find (\p -> p.from <= decidedOn && decidedOn <= p.to) ruleThen.rates
    pure
      LineTax
        { basisPoints = period.basisPoints
        , amount = share (fromInteger period.basisPoints / 10000) line.net
        , decidedOn
        , citation = ruleThen.citation
        }

  ruleOn date category = do
    rules <- rulesFor book place (yearOf date)
    maybe (Left (missing date category)) Right $
      find (\r -> r.region == terms.customer.region && r.category == category) rules.salesTax

  missing date category = NoSalesTaxRule terms.customer.region category (yearOf date)
