module SalesTaxByRuleSpec (spec) where

import Booking.Invoice
import Booking.Invoice.Decide
import Booking.Money (Money (..))
import Booking.Rules
import Booking.SalesTax (salesTaxFor)
import Booking.SalesTaxByRule (SalesTaxByRule (..), TaxedLineItem (TaxedLineItem), salesTaxByRule)
import Data.Time (Day)
import Gen
import Support
import Test.Hspec
import Test.QuickCheck

spec :: RuleBook -> Spec
spec ruleBook = do
  it "shows a line item under the rule that decided its tax" $
    [u | u <- uses 2025 [(InvoiceId 1, lateMaryland)], not (null u.lineItems)]
      `shouldSatisfy` \case
        [u] ->
          (u.rule.region, u.rule.category, u.tax) == (Region "MD", software, dollars 30)
            && u.lineItems
              == [TaxedLineItem (InvoiceId 1) (InvoiceNumber "2025-0001") "Acme" (day 2025 7 20) (dollars 1000) 300 (dollars 30)]
        _ -> False

  it "goes by the date that decided the tax, not by the date of the invoice" $ do
    let decemberInvoice = issued (day 2025 12 20) (maryland (day 2025 12 1))
    map (length . (.lineItems)) (uses 2025 [(InvoiceId 1, decemberInvoice)]) `shouldSatisfy` all (== 0)
    sum (map (length . (.lineItems)) (uses 2026 [(InvoiceId 1, decemberInvoice)])) `shouldBe` 1

  it "shows rules that were not used, too" $
    length (uses 2025 []) `shouldBe` 8

  it "keeps two taxes on the same line item apart" $ do
    let two = withSalesTax (const [taxRule "Federal" 500, taxRule "Provincial" 997.5]) 2025
        used = salesTaxByRule two [(InvoiceId 1, issuedUnder (validBook [two]) (day 2025 5 1) (content (day 2025 5 1) (dollars 1000)))]
    [(u.rule.name, u.tax, length u.lineItems) | u <- used]
      `shouldBe` [("Federal", dollars 50, 1), ("Provincial", Money 9975, 1)]

  it "finds every line item of every invoice exactly once" $
    forAll (listOf genIssued) $ \invoices ->
      let found = concat [u.lineItems | year <- [2019 .. 2027], u <- uses year (zip (map InvoiceId [1 ..]) invoices)]
       in length found === length [t | i <- invoices, LineTaxes taxes <- i.taxes, t <- taxes]
 where
  uses year = salesTaxByRule (expectRight (rulesFor ruleBook us year))
  lateMaryland = issued (day 2025 6 20) (maryland (day 2025 6 20))
  maryland on = (content on (dollars 1000)) {customer = Customer "Acme" (Region "MD")}

  withSalesTax f year = let r = expectRight (rulesFor ruleBook us year) in r {salesTax = f r.salesTax}

  -- Issued under the real rules, unlike the invoices from "Support".
  issued = issuedUnder ruleBook

  issuedUnder :: RuleBook -> Day -> InvoiceContent -> IssuedInvoice
  issuedUnder rules on t = case run (testContext (day 2030 1 1)) {salesTaxOn = salesTaxFor rules us} [(on, SaveDraft t), (on, Issue)] of
    Right (Issued i) -> i
    other -> error (show other)
