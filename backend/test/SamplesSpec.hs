module SamplesSpec (spec) where

import Booking.Books
import Booking.Calendar
import Booking.Company
import Booking.CrossYear
import Booking.DemoCompanies
import Booking.Invoice
import Booking.Invoice.Event (RecordedEvent (..))
import Booking.Invoice.Event qualified as Event
import Booking.Money
import Booking.Recognition
import Booking.Report
import Booking.Rules
import Booking.Samples
import Data.List (sort)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Time
import Gen
import Test.Hspec
import Test.QuickCheck hiding (replay)

spec :: RuleBook -> Spec
spec ruleBook = do
  describe "a sample year" $ do
    it "is the same for the same seed, and different for another" $ do
      invent plan `shouldBe` invent plan
      invent plan `shouldNotBe` invent plan {seed = 2}

    it "never asks for anything the rules refuse, whatever the plan" $
      forAll genPlan $ \p -> forAll (choose (0, 30)) $ \used -> forAll (elements [us, canada]) $ \place ->
        case generateSampleYear ruleBook (companyIn place) now today used p of
          Left e -> counterexample (show e) False
          Right histories ->
            conjoin
              [ length histories === p.invoices
              , map numberOf histories === [invoiceNumber p.year (used + n) | n <- [1 .. p.invoices]]
              , property (all ((== p.year) . yearOf) (concatMap issueDates histories))
              , property (sorted (concatMap issueDates histories))
              , property (all (all ((<= today) . (.on))) histories)
              , property (all (sorted . map (.recordedAt)) histories)
              , property (all (all ((<= now) . (.recordedAt))) histories)
              ]

    it "adds up to roughly the sales that were asked for" $
      forAll genPlan $ \p -> p.invoices >= 20 ==>
        let priced = either (error . show) (foldMap firstPrice) (invent p)
         in counterexample (show (priced, p.sales)) $
              priced >= share (8 / 10) p.sales && priced <= share (12 / 10) p.sales

    it "refuses a year that has not started, a year before the company, and silly sizes" $ do
      invent (planFor 2027 (dollars 200000)) `shouldBe` Left (YearNotOpen 2019 2026)
      invent (planFor 2018 (dollars 200000)) `shouldBe` Left (YearNotOpen 2019 2026)
      map (\n -> invent plan {invoices = n}) [0, 501] `shouldBe` replicate 2 (Left (TooManyOrFew 500))

    it "refuses sales that are too low for so many invoices" $ do
      map (invent . planFor 2024 . Money) [-100, 0, 14999] `shouldBe` replicate 3 (Left (SalesTooLow (dollars 5)))
      fmap length (invent (planFor 2024 (dollars 150))) `shouldBe` Right 30

    it "never adds up to more than the sales that were asked for, even when they are low" $
      forAll genPlan $ \p -> forAll (choose (500, 2000)) $ \each ->
        let sales = Money (each * toInteger p.invoices)
            priced = either (error . show) (foldMap firstPrice) (invent SampleYear {year = p.year, business = p.business, sales, invoices = p.invoices, seed = p.seed})
         in counterexample (show (priced, sales)) $
              -- Each price is rounded to a cent.
              priced <= sales <> Money (toInteger p.invoices)

  describe "the demo companies" $ do
    it "show every kind of event, and customers who pay late, in part or not at all" $ do
      let histories = concatMap (concat . snd) demo
          kinds = [kind r.event | h <- histories, r <- h]
          payments h = [r.on | r@RecordedEvent {event = Event.PaymentReceived _} <- h]
      sort (Map.keys (Map.fromList [(k, ()) | k <- kinds]))
        `shouldBe` ["Credited", "Drafted", "Edited", "Issued", "Paid", "Reissued", "Voided"]
      length [() | h <- histories, length (payments h) > 1] `shouldSatisfy` (> 10)
      length [() | h <- histories, Right (Issued i) <- [replay h], any (> dueOn i.issuedOn i.content) (payments h)] `shouldSatisfy` (> 10)
      length [() | h <- histories, null (payments h)] `shouldSatisfy` (> 10)

    it "stand on the same day for people in Vancouver and in Auckland" $ do
      let endOf d zone = localTimeToUTC (hoursToTimeZone zone) (LocalTime d (TimeOfDay 23 59 59))
          onItsDay r zone = r.recordedAt > endOf (addDays (-1) r.on) zone && r.recordedAt <= endOf r.on zone
      [r | r <- concat (concatMap (concat . snd) demo), not (all (onItsDay r) [-8, 13])] `shouldBe` []

    it "are three from the US and one from Canada" $
      map ((.jurisdiction) . fst) demo `shouldBe` [us, us, us, canada]

    it "include one that has to give up the cash method in 2025, and not before" $
      map (methodsOf . fst) (filter ((== CashBasis) . (.wants) . fst) (take 3 demo))
        `shouldBe` [ [Cash | _ <- [2019 .. 2026 :: Year']]
                   , [if y < 2025 then Cash else Accrual usTreatment | y <- [2019 .. 2026 :: Year']]
                   ]

    it "in the US add up to the same amounts as ever" $
      [[(t.recognized.cents, t.adjustment.cents) | y <- [2024 .. 2026], let t = (report c years y).totals] | (c, years) <- take 3 demo]
        `shouldBe` [ [(30341790, 0), (40399560, 0), (39321060, 0)]
                   , [(269166954, 0), (358285656, 0), (462648783, 0)]
                   , [(4290826980, 0), (5476918765, 40252169), (5543469940, 40252169)]
                   ]

    it "include one that defers prepayments every year" $ do
      let (company', years) = head' [c | c <- demo, (fst c).wants == AccrualBasis]
          reports = [report company' years y | y <- [2019 .. 2025]]
      map (\r -> any ((== Just AwaitingWork) . (.awaiting)) r.crossYearInvoices) reports `shouldBe` map (const True) reports

    it "include a Canadian one that may not use cash, and whose income can wait for years" $ do
      let (company', years) = head' [c | c <- demo, (fst c).jurisdiction == canada]
          report2024 = report company' years 2024
      company'.wants `shouldBe` CashBasis
      methodsOf company' `shouldBe` [Accrual PrepaymentTreatment {dueCountsAsReceived = False, deferral = UntilEarned} | _ <- [2019 .. 2026 :: Year']]
      -- Sold before 2024, and still not all earned when it ends.
      [() | r <- report2024.crossYearInvoices, r.awaiting == Just AwaitingWork, yearOf r.issuedOn < 2024] `shouldNotBe` []

    it "shows an adjustment worth noticing in the year of the method change" $ do
      let (company', years) = head' [c | c <- demo, length (filter (/= Cash) (methodsOf (fst c))) == 2]
          r = report company' years 2025
      abs r.totals.adjustment.cents `shouldSatisfy` (> 10000000)
 where
  invent = generateSampleYear ruleBook company now today 0
  demo = [(c, [either (error . show) id (generateSampleYear ruleBook c now today 0 y) | y <- years]) | (c, years) <- demoCompanies 2026]
  methodsOf c = case lookup' c of
    years -> [(report c years y).decision.method | y <- [2019 .. 2026]]
  lookup' c = head' [years | (c', years) <- demo, c' == c]
  report c years y = either (error . show) id (yearlyReport ruleBook c AsTheRulesSay (numbered years) y)
  numbered :: [[[RecordedEvent]]] -> Map InvoiceId [RecordedEvent]
  numbered = Map.fromList . zip (map InvoiceId [1 ..]) . concat

type Year' = Integer

head' :: [a] -> a
head' = \case
  a : _ -> a
  [] -> error "expected at least one"

today :: Day
today = day 2026 12 31

-- | Early in the morning, before the time at which events of other days are recorded.
now :: UTCTime
now = UTCTime today (9 * 60 * 60)

plan :: SampleYear
plan = planFor 2024 (dollars 200000)

planFor :: Integer -> Money -> SampleYear
planFor year sales = SampleYear {year, business = Projects, sales, invoices = 30, seed = 1}

genPlan :: Gen SampleYear
genPlan = do
  year <- choose (2019, 2026)
  business <- elements [Projects, Subscriptions, LongSubscriptions, ProjectsAndSubscriptions]
  sales <- dollars <$> elements [500, 20000, 350000, 50000000]
  invoices <- choose (1, 80)
  seed <- arbitrary
  pure SampleYear {year, business, sales, invoices, seed}

company :: Company
company = companyIn us

companyIn :: Jurisdiction -> Company
companyIn jurisdiction =
  Company
    { name = "Test"
    , about = ""
    , jurisdiction
    , kind = Corporation
    , startedIn = 2019
    , wants = CashBasis
    , prepayments = Defer
    }

numberOf :: [RecordedEvent] -> InvoiceNumber
numberOf h = head' [as.number | RecordedEvent {event = Event.Issued as} <- h]

issueDates :: [RecordedEvent] -> [Day]
issueDates h = [r.on | r@RecordedEvent {event = Event.Issued _} <- h]

-- | The price when the invoice was first sent.
firstPrice :: [RecordedEvent] -> Money
firstPrice h = mconcat [lineItemsTotal as.content | RecordedEvent {event = Event.Issued as} <- h]

sorted :: (Ord a) => [a] -> Bool
sorted xs = and (zipWith (<=) xs (drop 1 xs))

kind :: Event.Event -> String
kind = \case
  Event.Drafted _ -> "Drafted"
  Event.Saved _ -> "Drafted"
  Event.Issued _ -> "Issued"
  Event.Edited _ -> "Edited"
  Event.EditDiscarded -> "EditDiscarded"
  Event.Reissued _ -> "Reissued"
  Event.PaymentReceived _ -> "Paid"
  Event.Credited _ -> "Credited"
  Event.Voided _ -> "Voided"
