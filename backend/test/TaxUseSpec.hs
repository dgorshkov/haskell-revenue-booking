module TaxUseSpec (spec) where

import Booking.Invoice hiding (net, tax)
import Booking.Report (InvoiceId (..))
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

  it "finds every line of every invoice exactly once" $
    forAll (listOf genLive) $ \invoices ->
      let found = concat [u.lines | year <- [2019 .. 2027], u <- uses year (zip (map InvoiceId [1 ..]) invoices)]
       in length found === sum (map (length . (.terms.lines)) invoices)
 where
  uses year = usesOfSalesTax (either (error . show) id (rulesFor book us year))
  lateMaryland = issued (day 2025 6 20) (maryland (day 2025 6 20))
  maryland on = (terms on (dollars 1000)) {customer = Customer "Acme" (Region "MD")}

  -- Issued under the real rules, unlike the invoices from 'Gen'.
  issued :: Day -> Terms -> LiveInvoice
  issued on t = case run realRules [(on, SaveDraft t), (on, Issue)] of
    Right (Live i) -> i
    other -> error (show other)
  realRules = (testContext (day 2030 1 1)) {taxOn = salesTaxFor book us}
