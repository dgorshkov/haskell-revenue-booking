-- | Sales tax by region, product and date.
module Booking.SalesTax (salesTaxFor, salesTaxCharged) where

import Booking.Calendar
import Booking.Invoice
import Booking.Money
import Booking.Rules
import Data.Foldable (toList)
import Data.Maybe (listToMaybe)
import Data.Set qualified as Set
import Data.Time (Day)

-- | The taxes on each line item of an invoice issued on this day.
--
-- A region and product without a rule is an error. An invoice that is known to be
-- untaxed has a rule that says 0%.
salesTaxFor :: RuleBook -> Jurisdiction -> Day -> InvoiceContent -> Either RuleError [LineTaxes]
salesTaxFor ruleBook jurisdiction issuedOn content = traverse taxesOnLineItem (toList content.lines)
 where
  -- The rules in force when the invoice is issued say which taxes there are, and
  -- which date decides the rate of each.
  taxesOnLineItem lineItem = do
    rulesAtIssue <- rulesOn issuedOn lineItem.category
    LineTaxes <$> traverse (taxOnLineItem lineItem) rulesAtIssue

  taxOnLineItem lineItem ruleAtIssue = do
    let decidedOn = case ruleAtIssue.decidedBy of
          ServiceStart -> workStarts content
          PaymentDue -> dueOn issuedOn content
          InvoiceDate -> issuedOn
    rulesOnTaxDate <- rulesOn decidedOn lineItem.category
    (rule, period) <-
      maybe (Left (missing decidedOn lineItem.category)) Right $
        listToMaybe [(r, p) | r <- rulesOnTaxDate, r.name == ruleAtIssue.name, p <- r.rates, p.from <= decidedOn, decidedOn <= p.to]
    pure
      LineTax
        { name = rule.name
        , basisPoints = period.basisPoints
        , amount = share (toRational period.basisPoints / 10000) lineItem.net
        , decidedOn
        , citation = rule.citation
        }

  rulesOn date category = do
    rules <- rulesFor ruleBook jurisdiction (yearOf date)
    case filter (\r -> r.region == content.customer.region && r.category == category) rules.salesTax of
      [] -> Left (missing date category)
      found -> Right found

  missing date category = NoSalesTaxRule content.customer.region category (yearOf date)

-- | The tax charged on an invoice by day: all of it when the invoice is issued,
-- less the tax in each credit note on its day.
salesTaxCharged :: IssuedInvoice -> [(Day, Money)]
salesTaxCharged invoice = zip (invoice.issuedOn : creditNoteDays) (zipWith minus totals (mempty : totals))
 where
  creditNoteDays = Set.toAscList (Set.fromList (map (.on) invoice.creditNotes))
  totals = salesTaxTotal invoice : map taxAfterCreditNotes creditNoteDays
  taxAfterCreditNotes day = (grossTotal invoice `minus` creditedThrough invoice day) `minus` netAfterCreditNotes invoice day
