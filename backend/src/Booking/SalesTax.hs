-- | Sales tax by place, product and date.
module Booking.SalesTax (salesTaxFor, taxCharged) where

import Booking.Invoice
import Booking.Money
import Booking.Recognition (priceAfterCredits)
import Booking.Rules
import Data.Foldable (toList)
import Data.Maybe (listToMaybe)
import Data.Set qualified as Set
import Data.Time (Day)

-- | The taxes on each line of an invoice issued on this day.
--
-- A place and product without a rule is an error. An invoice that is known to be
-- untaxed has a rule that says 0%.
salesTaxFor :: RuleBook -> Jurisdiction -> Day -> Terms -> Either RuleError [LineTaxes]
salesTaxFor book place issuedOn terms = traverse taxesOnLine (toList terms.lines)
 where
  -- The rules in force when the invoice is issued say which taxes there are, and
  -- which date decides the rate of each.
  taxesOnLine line = do
    rulesNow <- rulesOn issuedOn line.category
    LineTaxes <$> traverse (taxOnLine line) rulesNow

  taxOnLine line ruleNow = do
    let decidedOn = case ruleNow.decidedBy of
          ServiceStart -> workStarts terms
          PaymentDue -> dueOn issuedOn terms
          InvoiceDate -> issuedOn
    rulesThen <- rulesOn decidedOn line.category
    (rule, period) <-
      maybe (Left (missing decidedOn line.category)) Right $
        listToMaybe [(r, p) | r <- rulesThen, r.name == ruleNow.name, p <- r.rates, p.from <= decidedOn, decidedOn <= p.to]
    pure
      LineTax
        { name = rule.name
        , basisPoints = period.basisPoints
        , amount = share (toRational period.basisPoints / 10000) line.net
        , decidedOn
        , citation = rule.citation
        }

  rulesOn date category = do
    rules <- rulesFor book place (yearOf date)
    case filter (\r -> r.region == terms.customer.region && r.category == category) rules.salesTax of
      [] -> Left (missing date category)
      found -> Right found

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
