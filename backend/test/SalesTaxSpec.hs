module SalesTaxSpec (spec) where

import Booking.Invoice
import Booking.Invoice.Decide
import Booking.Money
import Booking.Rules
import Booking.SalesTax
import Data.List.NonEmpty (NonEmpty (..))
import Data.Scientific (Scientific)
import Data.Text (Text)
import Data.Time (Day)
import Gen
import Test.Hspec

spec :: RuleBook -> Spec
spec ruleBook = do
  describe "decided by the day the service starts" $ do
    it "leaves a California subscription untaxed up to the last day of 2026" $ do
      rateFor "CA" "software" (day 2026 12 31) (day 2027 1 5) `shouldBe` Right 0
      rateFor "CA" "software" (day 2027 1 1) (day 2026 12 20) `shouldBe` Right 725

    it "follows Chicago's yearly increases" $
      [rateFor "IL-CHI" "software" (day y 1 1) (day y 1 1) | y <- [2019 .. 2027]]
        `shouldBe` map Right [525, 725, 900, 900, 900, 900, 1100, 1500, 1500]

    it "taxes Washington IT services from October 2025, and software all along" $ do
      rateFor "WA" "itServices" (day 2025 9 30) (day 2025 10 15) `shouldBe` Right 0
      rateFor "WA" "itServices" (day 2025 10 1) (day 2025 10 15) `shouldBe` Right 650
      rateFor "WA" "software" (day 2019 1 1) (day 2019 1 1) `shouldBe` Right 650

  describe "decided by the day the payment is due" $ do
    it "taxes Maryland software in two separate periods" $
      [ rateFor "MD" "software" (day 2021 1 1) due
      | due <- [day 2021 3 13, day 2021 3 14, day 2022 6 30, day 2022 7 1, day 2025 6 30, day 2025 7 1]
      ]
        `shouldBe` map Right [0, 600, 600, 0, 0, 300]

    it "uses the due date even when the service started under the old rate" $
      rateFor "MD" "itServices" (day 2025 6 20) (day 2025 7 20) `shouldBe` Right 300

  describe "the amount" $ do
    it "is worked out for each line item, each with its own rate" $
      fmap (map (totalTax . pure)) (salesTaxFor ruleBook us (day 2025 11 1) twoLines)
        `shouldBe` Right [Money 6500, Money 65]

    it "is zero for a line item that is known to be untaxed" $
      fmap (map (totalTax . pure)) (salesTaxFor ruleBook us (day 2025 2 1) (invoiceIn "CA" "software" (day 2025 2 1)))
        `shouldBe` Right [mempty]

  describe "several taxes on one line item" $ do
    let rules = [taxRule "Federal" 500, taxRule "Provincial" 997.5]
    it "are each worked out on the price without tax, and rounded by themselves" $ do
      fmap (map amounts) (taxesUnder rules (day 2025 5 1) (invoiceIn "CA" "software" (day 2025 5 1)))
        `shouldBe` Right [[("Federal", dollars 5), ("Provincial", Money 998)]]
      fmap (map amounts) (taxesUnder rules (day 2025 5 1) (content (day 2025 5 1) (dollars 1000)))
        `shouldBe` Right [[("Federal", dollars 50), ("Provincial", Money 9975)]]

    it "can go by different dates" $ do
      let fromJuly = [RatePeriod (day 2025 1 1) (day 2025 6 30) 0, RatePeriod (day 2025 7 1) (day 2025 12 31) 700]
          mixed = [taxRule "Federal" 500, (taxRule "Provincial" 0) {decidedBy = ServiceStart, rates = fromJuly}]
          taxed issuedOn start = map amounts <$> taxesUnder mixed issuedOn (invoiceIn "CA" "software" start)
      taxed (day 2025 7 5) (day 2025 6 30) `shouldBe` Right [[("Federal", dollars 5), ("Provincial", mempty)]]
      taxed (day 2025 6 20) (day 2025 7 1) `shouldBe` Right [[("Federal", dollars 5), ("Provincial", dollars 7)]]

  describe "decided by the date of the invoice" $ do
    let fromApril = [RatePeriod (day 2025 1 1) (day 2025 3 31) 1500, RatePeriod (day 2025 4 1) (day 2025 12 31) 1400]
        rules = [(taxRule "Harmonized" 0) {rates = fromApril}]
        rateOn issuedOn = map (map (.basisPoints) . taxesOf) <$> taxesUnder rules issuedOn (invoiceIn "CA" "software" (day 2025 6 1)) {paymentDays = 30}
    it "changes with the invoice of the first new day, whatever the service and due dates" $ do
      rateOn (day 2025 3 31) `shouldBe` Right [[1500]]
      rateOn (day 2025 4 1) `shouldBe` Right [[1400]]

    it "keeps the rate of the original invoice when it is issued again" $ do
      let world = (testContext (day 2030 1 1)) {salesTaxOn = salesTaxFor (bookWith rules) us}
          original = invoiceIn "CA" "software" (day 2025 6 1)
          story = [(day 2025 3 31, SaveDraft original), (day 2025 3 31, Issue), (day 2025 4 10, Edit original {lines = LineItem "Work" software (dollars 200) :| []}), (day 2025 4 10, Reissue)]
      case run world story of
        Right (Issued i) -> salesTaxTotal i `shouldBe` dollars 30
        other -> expectationFailure (show other)

  describe "missing rules" $ do
    it "are an error for an unknown place or product" $ do
      rateFor "TX" "software" (day 2025 1 1) (day 2025 1 1)
        `shouldBe` Left (NoSalesTaxRule (Region "TX") software 2025)
      rateFor "CA" "hardware" (day 2025 1 1) (day 2025 1 1)
        `shouldBe` Left (NoSalesTaxRule (Region "CA") (Category "hardware") 2025)

    it "are an error for a year without rules" $
      rateFor "CA" "software" (day 2031 1 1) (day 2031 1 1) `shouldBe` Left (NoRulesFor us 2031)
 where
  -- The rate for a service that starts on one day and is due for payment on another.
  rateFor :: Text -> Text -> Day -> Day -> Either RuleError Scientific
  rateFor region category start due =
    sum . map (.basisPoints) . concatMap taxesOf <$> salesTaxFor ruleBook us due (invoiceIn region category start) {paymentDays = 0}

  taxesOf (LineTaxes taxes) = taxes
  amounts (LineTaxes taxes) = [(t.name, t.amount) | t <- taxes]

  taxesUnder rules = salesTaxFor (bookWith rules) us
  bookWith rules = either (error . show) id $ do
    r <- rulesFor ruleBook us 2025
    pure $ validBook [r {salesTax = rules}]

  invoiceIn region category start =
    (content start (dollars 100))
      { customer = Customer "Acme" (Region region)
      , lines = LineItem "Work" (Category category) (dollars 100) :| []
      }

  twoLines =
    (invoiceIn "WA" "software" (day 2025 11 1))
      { lines = LineItem "Licence" software (dollars 1000) :| [LineItem "Setup" (Category "itServices") (Money 1000)]
      }
