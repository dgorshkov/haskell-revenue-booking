module SalesTaxSpec (spec) where

import Booking.Invoice
import Booking.Money
import Booking.Rules
import Booking.SalesTax
import Data.List.NonEmpty (NonEmpty (..))
import Data.Text (Text)
import Data.Time (Day)
import Gen
import Test.Hspec

spec :: RuleBook -> Spec
spec book = do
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
    it "is worked out line by line, each with its own rate" $
      fmap (map (.amount)) (salesTaxFor book us (day 2025 11 1) twoLines)
        `shouldBe` Right [Money 6500, Money 65]

    it "is zero for a line that is known to be untaxed" $
      fmap (map (.amount)) (salesTaxFor book us (day 2025 2 1) (invoiceIn "CA" "software" (day 2025 2 1)))
        `shouldBe` Right [mempty]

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
  rateFor :: Text -> Text -> Day -> Day -> Either RuleError Integer
  rateFor region category start due =
    sum . map (.basisPoints) <$> salesTaxFor book us due (invoiceIn region category start) {paymentDays = 0}

  invoiceIn region category start =
    (terms start (dollars 100))
      { customer = Customer "Acme" (Region region)
      , lines = Line "Work" (Category category) (dollars 100) :| []
      }

  twoLines =
    (invoiceIn "WA" "software" (day 2025 11 1))
      { lines = Line "Licence" software (dollars 1000) :| [Line "Setup" (Category "itServices") (Money 1000)]
      }
