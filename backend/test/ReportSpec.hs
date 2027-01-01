module ReportSpec (spec) where

import Booking.Books
import Booking.Company
import Booking.CrossYear
import Booking.Invoice
import Booking.Invoice.Decide
import Booking.Invoice.Event (RecordedEvent (..))
import Booking.Recognition
import Booking.Report
import Booking.Rules
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Time (Day)
import Gen
import System.Timeout (timeout)
import Test.Hspec
import Test.QuickCheck

spec :: RuleBook -> Spec
spec ruleBook = do
  describe "totals" $ do
    it "keep sales tax apart from revenue" $
      (reportFor studio 2025 [paidJob]).totals
        `shouldBe` Totals {recognized = dollars 1000, adjustment = mempty, revenue = dollars 1000, salesTax = dollars 100}

    it "take the tax on a credit note off again when it is issued" $ do
      let credited = events (day 2025 1 5) (content (day 2025 1 5) (dollars 1000)) [(day 2026 2 1, IssueCreditNote (CreditNote (dollars 220) "late"))]
      (reportFor agency 2025 [credited]).totals.salesTax `shouldBe` dollars 100
      (reportFor agency 2026 [credited]).totals.salesTax `shouldBe` dollars (-20)
      (reportFor agency 2026 [credited]).totals.recognized `shouldBe` dollars (-200)

    it "leave out drafts and voided invoices" $ do
      let draft = recorded [(day 2025 1 5, SaveDraft (content (day 2025 1 5) (dollars 1000)))]
          void = events (day 2025 1 5) (content (day 2025 1 5) (dollars 1000)) [(day 2025 1 6, VoidInvoice "sent twice")]
      (reportFor agency 2025 [draft, void]).totals `shouldBe` Totals mempty mempty mempty mempty

    it "always equal the sum of the entries and of the months" $
      forAll genHistories $ \histories -> forAll (elements [studio, agency]) $ \company ->
        forAll (choose (2020, 2027)) $ \y ->
          let r = reportOf company y histories
           in r.totals.recognized === foldMap (.amount) r.entries
                .&&. r.totals.recognized === foldMap (.recognized) r.months
                .&&. r.totals.adjustment === foldMap (.amount) r.installments
                .&&. length r.months === 12

  describe "a company with very many invoices" $
    it "gets its report quickly, with the entries in order" $ do
      let subscription = (content (day 2025 1 1) (dollars 3650)) {work = Work (day 2025 1 1) (day 2025 12 31)}
          r = reportFor agency 2025 (replicate 10000 (events (day 2025 1 1) subscription []))
      -- Takes about a second. It took more than twenty when the time grew with the square.
      done <- timeout 10_000_000 (r.totals.recognized `shouldBe` dollars 36500000)
      done `shouldBe` Just ()
      map (.invoice) (take 3 r.entries) `shouldBe` map InvoiceId [1, 2, 3]
      length r.entries `shouldBe` 120000

  describe "invoices that cross a year" $ do
    -- Issued in December 2024, paid in February 2025.
    let december = events (day 2024 12 20) (content (day 2024 12 15) (dollars 1000)) [(day 2025 2 10, RecordPayment (dollars 1100))]

    it "are listed in both years under cash, once waiting and once counted" $ do
      map amounts (reportFor studio 2024 [december]).crossYearInvoices
        `shouldBe` [(mempty, mempty, dollars 1000, Just AwaitingPayment)]
      map amounts (reportFor studio 2025 [december]).crossYearInvoices
        `shouldBe` [(mempty, dollars 1000, mempty, Nothing)]

    it "are not listed under accrual when the work was done in the year of issue" $ do
      (reportFor agency 2024 [december]).crossYearInvoices `shouldBe` []
      (reportFor agency 2025 [december]).crossYearInvoices `shouldBe` []

    it "show what a prepaid subscription still has to earn" $
      map amounts (reportFor agency 2024 [events (day 2024 10 1) (content (day 2024 10 1) (dollars 3650)) {work = Work (day 2024 10 1) (day 2025 9 30)} []]).crossYearInvoices
        `shouldBe` [(mempty, dollars 920, dollars 2730, Just AwaitingWork)]

  describe "a year with a change of method" $ do
    let straddling = events (day 2024 12 20) (content (day 2024 12 15) (dollars 500000)) [(day 2025 2 10, RecordPayment (dollars 550000))]
        big y n = events (day y 6 1) (content (day y 6 1) (dollars (n * 1000000))) [(day y 6 1, RecordPayment (dollars (n * 1100000)))]
        report = reportFor studio 2025 [straddling, big 2022 25, big 2023 33, big 2024 41]

    it "shows the old method, the adjustment and the invoice behind it" $ do
      fmap (\s -> (s.previousMethod, s.adjustment)) report.methodChange `shouldBe` Just (Cash, dollars 500000)
      report.totals.adjustment `shouldBe` dollars 125000
      map (.adjustedThisYear) report.crossYearInvoices `shouldBe` [dollars 500000]

  describe "looking back" $ do
    let original = events (day 2024 5 1) (content (day 2024 5 1) (dollars 1000)) []
        corrected =
          recorded
            [ (day 2024 5 1, SaveDraft (content (day 2024 5 1) (dollars 1000)))
            , (day 2024 5 1, Issue)
            , (day 2026 3 1, Edit (content (day 2024 5 1) (dollars 1500)))
            , (day 2026 3 2, Reissue)
            ]

    it "changes an old year when an old invoice is reissued" $
      (reportFor agency 2024 [corrected]).totals.recognized `shouldBe` dollars 1500

    it "still gives the old answer for a date before the correction" $
      (reportOf agency 2024 <$> asItStood (noon (day 2026 2 1)) 2024 (numbered [corrected]))
        `shouldBe` Right (reportFor agency 2024 [original])

    it "leaves out invoices nobody knew of yet" $
      asItStood (noon (day 2024 4 30)) 2024 (numbered [corrected]) `shouldBe` Right Map.empty

    it "has no answer for a year that had not started, because its method was not known" $ do
      let inYear y = () <$ asItStood (noon (day 2024 12 31)) y (numbered [corrected])
      map inYear [2023, 2024, 2025] `shouldBe` [Right (), Right (), Left (NotStartedYet 2025)]

  describe "a comparison with the other method" $
    it "uses that method in every year" $ do
      let december = events (day 2024 12 20) (content (day 2024 12 15) (dollars 1000)) []
          compared y = (.totals.recognized) <$> yearlyReport ruleBook studio (AsIfAlways AccrualBasis) (numbered [december]) y
      map compared [2024, 2025] `shouldBe` [Right (dollars 1000), Right mempty]

  describe "an overview" $
    it "has one row for each year, equal to that year's report" $
      forAll genHistories $ \histories ->
        fmap (map (\y -> (y.year, y.totals))) (yearOverviews ruleBook studio AsTheRulesSay histories 2027)
          === Right [(y, (reportOf studio y histories).totals) | y <- [2019 .. 2027]]

  describe "problems" $ do
    it "are reported for a year without rules" $
      yearlyReport ruleBook studio AsTheRulesSay (numbered [paidJob]) 2031
        `shouldBe` Left (RulesProblem (NoRulesFor us 2028))
    it "are reported for a year before the company existed" $
      yearlyReport ruleBook studio AsTheRulesSay Map.empty 2018 `shouldBe` Left (BeforeTheFirstYear 2019)
    it "are reported for an impossible history, with the invoice" $
      yearlyReport ruleBook studio AsTheRulesSay (numbered [[]]) 2025
        `shouldBe` Left (BrokenHistory (InvoiceId 1) NoEvents)
 where
  reportFor company y = reportOf company y . numbered
  reportOf company y histories = either (error . show) id (yearlyReport ruleBook company AsTheRulesSay histories y)

  paidJob = events (day 2025 1 5) (content (day 2025 1 5) (dollars 1000)) [(day 2025 1 20, RecordPayment (dollars 1100))]

  amounts c = (c.recognizedBefore, c.recognizedThisYear, c.unrecognized, c.awaiting)

numbered :: [[RecordedEvent]] -> Map InvoiceId [RecordedEvent]
numbered = Map.fromList . zip (map InvoiceId [1 ..])

recorded :: [(Day, Command)] -> [RecordedEvent]
recorded = either (error . show) id . runEvents (testContext (day 2040 1 1))

events :: Day -> InvoiceContent -> [(Day, Command)] -> [RecordedEvent]
events on t later = recorded ((on, SaveDraft t) : (on, Issue) : later)

genHistories :: Gen (Map InvoiceId [RecordedEvent])
genHistories = numbered <$> resize 6 (listOf genLife)

-- | Wants cash, and may use it while it is small.
studio :: Company
studio = Company {name = "Studio", about = "", jurisdiction = us, kind = Corporation, startedIn = 2019, wants = CashBasis, prepayments = Defer}

agency :: Company
agency = Company {name = "Agency", about = "", jurisdiction = us, kind = Corporation, startedIn = 2019, wants = AccrualBasis, prepayments = Defer}
