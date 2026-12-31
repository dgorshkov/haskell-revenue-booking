-- | Sales tax by place, product and date.
module Booking.SalesTax (salesTaxFor) where

import Booking.Invoice
import Booking.Rules
import Data.Time (Day)

-- | The tax on each line of an invoice issued on this day.
--
-- A place and product without a rule is an error. An invoice that is known to be
-- untaxed has a rule that says 0%.
salesTaxFor :: RuleBook -> Jurisdiction -> Day -> Terms -> Either RuleError [LineTax]
salesTaxFor = error "not written yet"
