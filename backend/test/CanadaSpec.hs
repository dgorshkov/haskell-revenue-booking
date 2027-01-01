-- | The Canadian rule files, tried out on the cases that were hard to get right.
module CanadaSpec (spec) where

import Booking.Books
import Booking.Company
import Booking.Invoice
import Booking.Invoice.Event (RecordedEvent (..))
import Booking.Invoice.Event qualified as Event
import Booking.Money
import Booking.Recognition
import Booking.Report
import Booking.Rules
import Booking.SalesTax
import Data.List.NonEmpty (NonEmpty (..))
import Data.Map.Strict qualified as Map
import Data.Scientific (Scientific)
import Data.Text (Text)
import Data.Time (Day)
import Gen
import Test.Hspec

spec :: RuleBook -> Spec
spec ruleBook = do
  it "cover 2019 to 2027, in Canadian dollars" $ do
    yearsCovered ruleBook canada `shouldBe` [2019 .. 2027]
    [r.currency | Right r <- map (rulesFor ruleBook canada) [2019 .. 2027]] `shouldBe` replicate 9 "CAD"

  it "name a source for everything" $
    [ c.label
    | Right r <- map (rulesFor ruleBook canada) [2019 .. 2027]
    , c <- [r.income.accrual.citation, r.income.prepayments.citation] <> map (.citation) r.salesTax <> map (.citation) r.changes
    , c.label == "" || c.url == ""
    ]
      `shouldBe` []

  it "say what changed in 2025 and 2026, and that nothing did in the other years" $
    [map (.title) r.changes | Right r <- map (rulesFor ruleBook canada) [2019 .. 2027]]
      `shouldBe` replicate 6 []
        <> [["Nova Scotia: HST 15% to 14%"], ["Manitoba: RST on cloud software 0% to 7%"], []]

  describe "income" $ do
    it "does not let a company use cash, however small it is" $
      methodsIn (small Defer) `shouldBe` replicate 4 (Accrual PrepaymentTreatment {dueCountsAsReceived = False, deferral = UntilEarned})

    it "names the rule against cash" $
      [r.decision.cashRule | r <- take 1 (reports (small Defer))] `shouldBe` [Map.lookup Corporation (rulesIn 2025).income.cashMethod]

    it "of a plan of three years is held back until it is earned" $
      recognizedIn (small Defer) `shouldBe` map Money [604380, 1198905, 1198905, 597810]

    it "counts when it is received if the company does not want to defer" $
      recognizedIn (small IncludeOnReceipt) `shouldBe` [dollars 36000, mempty, mempty, mempty]

  describe "sales tax" $ do
    it "is the same as in the table of the requirements" $ do
      [(place, taxes "software" place (day 2024 5 1), taxes "itServices" place (day 2024 5 1)) | place <- places]
        `shouldBe` [ ("ON", [("HST", 1300)], [("HST", 1300)])
                   , ("NS", [("HST", 1500)], [("HST", 1500)])
                   , ("QC", [("GST", 500), ("QST", 997.5)], [("GST", 500), ("QST", 997.5)])
                   , ("BC", [("GST", 500), ("PST", 700)], [("GST", 500)])
                   , ("MB", [("GST", 500), ("RST", 0)], [("GST", 500)])
                   , ("AB", [("GST", 500)], [("GST", 500)])
                   ]

    it "in Nova Scotia goes down for invoices from 1 April 2025, whenever they are due" $ do
      taxes "software" "NS" (day 2025 3 31) `shouldBe` [("HST", 1500)]
      taxes "software" "NS" (day 2025 4 1) `shouldBe` [("HST", 1400)]

    it "in Manitoba applies to cloud software that starts in 2026, also when it was invoiced before" $ do
      starting (day 2025 12 31) (day 2025 12 15) "software" "MB" `shouldBe` [("GST", 500), ("RST", 0)]
      starting (day 2026 1 1) (day 2025 12 15) "software" "MB" `shouldBe` [("GST", 500), ("RST", 700)]
      starting (day 2026 1 1) (day 2026 1 15) "itServices" "MB" `shouldBe` [("GST", 500)]
 where
  places = ["ON", "NS", "QC", "BC", "MB", "AB"]

  taxes :: Text -> Text -> Day -> [(Text, Scientific)]
  taxes category place on = starting on on category place

  -- The taxes on work that starts on one day and is invoiced on another.
  starting :: Day -> Day -> Text -> Text -> [(Text, Scientific)]
  starting start issued category place =
    case salesTaxFor ruleBook canada issued sold of
      Right [LineTaxes found] -> [(t.name, t.basisPoints) | t <- found]
      other -> error (show other)
   where
    sold =
      (content start (dollars 100))
        { customer = Customer "Acme" (Region place)
        , lines = LineItem "Work" (Category category) (dollars 100) :| []
        , paymentDays = 30
        }

  small prepayments =
    Company
      { name = "Small"
      , about = ""
      , jurisdiction = canada
      , kind = Corporation
      , startedIn = 2025
      , wants = CashBasis
      , prepayments
      }

  -- 36,000 for three years from 1 July 2025, paid on the first day.
  threeYears =
    [ RecordedEvent {on = day 2025 7 1, recordedAt = noon (day 2025 7 1), event}
    | event <-
        [ Event.Drafted plan
        , Event.Issued Event.IssueDetails {number = InvoiceNumber "2025-0001", content = plan, taxes = [LineTaxes []]}
        , Event.PaymentReceived (dollars 36000)
        ]
    ]
  plan = (content (day 2025 7 1) (dollars 36000)) {work = Work (day 2025 7 1) (day 2028 6 30)}

  rulesIn = either (error . show) id . rulesFor ruleBook canada

  -- There are no rules for 2028 yet, so those of 2027 stand in for them.
  longer = either (error . show) id $ do
    known <- traverse (rulesFor ruleBook canada) [2019 .. 2027]
    pure $ validBook (known <> [r {year = 2028, salesTax = []} | r <- take 1 (reverse known)])

  reports company = [either (error . show) id (yearlyReport longer company AsTheRulesSay (Map.singleton (InvoiceId 1) threeYears) y) | y <- [2025 .. 2028]]
  methodsIn company = [r.decision.method | r <- reports company]
  recognizedIn company = [r.totals.recognized | r <- reports company]
