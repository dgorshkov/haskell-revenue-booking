module TaxUseSpec (spec) where

import Booking.Invoice hiding (net, tax)
import Booking.Report (InvoiceId (..))
import Booking.Money (Money (..))
import Booking.Rules
import Booking.SalesTax (salesTaxFor)
import Booking.TaxUse (RuleUse (..), TaxedLine (TaxedLine), usesOfSalesTax)
import Data.Time (Day)
import Gen
import Test.Hspec
import Test.QuickCheck

spec :: RuleBook -> Spec
spec book = do
  it "shows a line under the rule that decided its tax" $
    [u | u <- uses 2025 [(InvoiceId 1, lateMaryland)], not (null u.lines)]
      `shouldSatisfy` \case
        [u] ->
          (u.rule.region, u.rule.category, u.tax) == (Region "MD", software, dollars 30)
            && u.lines
              == [TaxedLine (InvoiceId 1) (InvoiceNumber "2025-0001") "Acme" (day 2025 7 20) (dollars 1000) 300 (dollars 30)]
        _ -> False

  it "goes by the date that decided the tax, not by the date of the invoice" $ do
    let decemberInvoice = issued (day 2025 12 20) (maryland (day 2025 12 1))
    map (length . (.lines)) (uses 2025 [(InvoiceId 1, decemberInvoice)]) `shouldSatisfy` all (== 0)
    sum (map (length . (.lines)) (uses 2026 [(InvoiceId 1, decemberInvoice)])) `shouldBe` 1

  it "shows rules that were not used, too" $
    length (uses 2025 []) `shouldBe` 8

  it "keeps two taxes on the same line apart" $ do
    let two = withSalesTax (const [taxRule "Federal" 500, taxRule "Provincial" 997.5]) 2025
        used = usesOfSalesTax two [(InvoiceId 1, issuedUnder (either (error . show) id (ruleBook [two])) (day 2025 5 1) (terms (day 2025 5 1) (dollars 1000)))]
    [(u.rule.name, u.tax, length u.lines) | u <- used]
      `shouldBe` [("Federal", dollars 50, 1), ("Provincial", Money 9975, 1)]

  it "finds every line of every invoice exactly once" $
    forAll (listOf genLive) $ \invoices ->
      let found = concat [u.lines | year <- [2019 .. 2027], u <- uses year (zip (map InvoiceId [1 ..]) invoices)]
       in length found === length [t | i <- invoices, LineTaxes taxes <- i.taxes, t <- taxes]
 where
  uses year = usesOfSalesTax (either (error . show) id (rulesFor book us year))
  lateMaryland = issued (day 2025 6 20) (maryland (day 2025 6 20))
  maryland on = (terms on (dollars 1000)) {customer = Customer "Acme" (Region "MD")}

  withSalesTax f year = either (error . show) (\r -> r {salesTax = f r.salesTax}) (rulesFor book us year)

  -- Issued under the real rules, unlike the invoices from 'Gen'.
  issued = issuedUnder book

  issuedUnder :: RuleBook -> Day -> Terms -> LiveInvoice
  issuedUnder rules on t = case run (testContext (day 2030 1 1)) {taxOn = salesTaxFor rules us} [(on, SaveDraft t), (on, Issue)] of
    Right (Live i) -> i
    other -> error (show other)
