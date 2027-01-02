module BooksSpec (spec) where

import Booking.Books
import Booking.Company
import Booking.Company qualified as Company
import Booking.Invoice
import Booking.Invoice.Decide
import Booking.MethodChange
import Booking.MethodDecision
import Booking.Money
import Booking.Recognition
import Booking.Rules
import Booking.Rules qualified as Rules
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Maybe (isJust)
import Data.Text (Text)
import Gen
import Support
import Test.Hspec
import Test.QuickCheck

spec :: RuleBook -> Spec
spec ruleBook = do
  describe "a corporation that wants the cash method" $ do
    it "keeps it while its average receipts are exactly at the limit" $ do
      methodIn 2025 (growing [30, 31, 32]) `shouldBe` Right Cash
      fmap (.passed) (testIn 2025 (growing [30, 31, 32])) `shouldBe` Just True

    it "loses it one cent above the limit" $
      methodIn 2025 (Map.insert "extra" (paidAtOnce 2024 (Money 3)) (growing [30, 31, 32]))
        `shouldBe` Right (Accrual usTreatment)

    it "is judged by that year's limit, not another's" $ do
      -- An average of $30.5M is fine in 2025 ($31M) and was not in 2024 ($30M).
      methodIn 2024 (Map.fromList [("a", paidAtOnce 2021 (halfMillions 61)), ("b", paidAtOnce 2022 (halfMillions 61)), ("c", paidAtOnce 2023 (halfMillions 61))])
        `shouldBe` Right (Accrual usTreatment)
      methodIn 2025 (Map.fromList [("a", paidAtOnce 2022 (halfMillions 61)), ("b", paidAtOnce 2023 (halfMillions 61)), ("c", paidAtOnce 2024 (halfMillions 61))])
        `shouldBe` Right Cash

    it "averages over the years it has existed when there are fewer than three" $
      fmap (\t -> (t.average, t.overYears)) (testFor testCompany {startedIn = 2024} 2025 (Map.singleton "a" (paidAtOnce 2024 (millions 40))))
        `shouldBe` Just (millions 40, [2024])

    it "has nothing to be judged by in its first year" $
      methodFor testCompany {startedIn = 2024} 2024 (Map.singleton "a" (paidAtOnce 2024 (millions 90))) `shouldBe` Right Cash

  describe "other companies" $ do
    it "lets an individual use the cash method at any size" $
      methodFor testCompany {kind = Individual} 2025 (growing [90, 90, 90]) `shouldBe` Right Cash

    it "leaves a company that wants accrual on accrual" $
      methodFor testCompany {wants = AccrualBasis} 2025 (growing [1, 1, 1]) `shouldBe` Right (Accrual usTreatment)

  describe "a forced change from cash to accrual" $ do
    -- $500,000 of work done in December 2024 and paid in February 2025.
    let straddling =
          issuedWith (day 2024 12 20) (content (day 2024 12 15) (dollars 500000)) [(day 2025 2 10, RecordPayment (dollars 550000))]
        invoices = Map.insert "straddling" straddling (growing [25, 33, 41, 45, 50])
        books = expectRight (keepBooks ruleBook testCompany AsTheRulesSay invoices 2027)
        booksIn y = Map.fromList [(b.year, b) | b <- books] Map.! y

    it "happens in 2025, when the average passes $31M, and not before" $
      [(b.year, b.decision.method) | b <- books, b.year >= 2023]
        `shouldBe` [(2023, Cash), (2024, Cash), (2025, Accrual usTreatment), (2026, Accrual usTreatment), (2027, Accrual usTreatment)]

    it "leaves the straddling invoice out of the entries of both years" $
      [(y, amount) | y <- [2024, 2025], ("straddling", RevenueEntry _ amount _) <- (booksIn y).entries] `shouldBe` []

    it "adjusts for it by $125,000 a year for four years" $ do
      fmap (.previousMethod) (booksIn 2025).methodChange `shouldBe` Just Cash
      fmap (.adjustment) (booksIn 2025).methodChange `shouldBe` Just (dollars 500000)
      fmap (.schedule) (booksIn 2025).methodChange `shouldBe` Just [(y, dollars 125000) | y <- [2025 .. 2028]]
      map (.installments) [booksIn 2025, booksIn 2026]
        `shouldBe` [[Installment 2025 1 4 (dollars 125000) Nothing], [Installment 2025 2 4 (dollars 125000) Nothing]]

    it "names the invoice behind the adjustment" $
      fmap (.adjustmentByInvoice) (booksIn 2025).methodChange `shouldBe` Just (Map.singleton "straddling" (dollars 500000))

    it "does not happen when comparing as if cash had always been used" $
      fmap (map (isJust . (.methodChange))) (keepBooks ruleBook testCompany (AsIfAlways CashBasis) invoices 2027)
        `shouldBe` Right (replicate 9 False)

  it "takes an adjustment that lowers income in one go" $ do
    -- Paid up front in 2024 for work in 2025: cash counted it all, accrual would not have.
    let early = issuedWith (day 2024 12 1) (content (day 2025 3 1) (dollars 400000)) [(day 2024 12 5, RecordPayment (dollars 440000))]
        books = keepBooks ruleBook testCompany AsTheRulesSay (Map.insert "early" early (growing [25, 33, 41])) 2025
    fmap ((fmap (.schedule) . (.methodChange)) . last) books `shouldBe` Right (Just [(2025, dollars (-400000))])

  it "goes back to cash once receipts have dropped, and books nothing when there is nothing to adjust" $ do
    let books = keepBooks ruleBook testCompany AsTheRulesSay (growing [25, 33, 41]) 2026
    fmap (map (\b -> (b.year, b.decision.method, b.installments)) . drop 6) books
      `shouldBe` Right [(2025, Accrual usTreatment, []), (2026, Cash, [])]

  describe "going back to cash while an increase is still being spread" $ do
    -- As above, $500,000 to spread from 2025 on, but receipts drop in time for 2026.
    let straddling =
          issuedWith (day 2024 12 20) (content (day 2024 12 15) (dollars 500000)) [(day 2025 2 10, RecordPayment (dollars 550000))]
        installments rules =
          map (\b -> (b.year, b.installments)) . drop 6
            <$> keepBooks rules testCompany AsTheRulesSay (Map.insert "straddling" straddling (growing [25, 33, 41])) 2027

    it "counts all that is left at once" $
      installments ruleBook
        `shouldBe` Right
          [ (2025, [Installment 2025 1 4 (dollars 125000) Nothing])
          , (2026, [Installment 2025 2 4 (dollars 375000) (restDue 2026)])
          , (2027, [])
          ]

    it "keeps spreading it where the rules do not ask for that" $
      (installments (changing (\rule -> rule {restDueOnReturnToCash = Nothing})))
        `shouldBe` Right [(y, [Installment 2025 n 4 (dollars 125000) Nothing]) | (y, n) <- [(2025, 1), (2026, 2), (2027, 3)]]

  it "stops when the method changes and there is no rule for that" $ do
    let withoutRule = [r {income = r.income {Rules.methodChange = Nothing}} | y <- yearsCovered ruleBook us, Right r <- [rulesFor ruleBook us y]]
        books = keepBooks (validBook withoutRule) testCompany
        lastMethod invoices = fmap ((.decision.method) . last) (books AsTheRulesSay invoices 2025)
    lastMethod (growing [1, 1, 1]) `shouldBe` Right Cash
    lastMethod (growing [25, 33, 41]) `shouldBe` Left (NoMethodChangeRule us 2025)

  it "defers as long as the rules allow, and only if the company wants to" $ do
    let treatment rule c = prepaymentTreatmentFor c <$> (withDeferral rule <$> rulesFor ruleBook us 2025)
        withDeferral rule r = r {income = withRule rule r.income}
        withRule rule (IncomeRules a c p m) = IncomeRules a c (PrepaymentRule rule p.citation) m
    treatment UntilEarned testCompany `shouldBe` Right (PrepaymentTreatment True UntilEarned)
    treatment NoDeferral testCompany `shouldBe` Right usWithoutDeferral
    treatment UntilEarned testCompany {Company.prepayments = IncludeOnReceipt} `shouldBe` Right usWithoutDeferral

  it "stops at a year without rules" $
    (() <$ keepBooks ruleBook testCompany AsTheRulesSay (growing [1, 1, 1]) 2028) `shouldBe` Left (NoRulesFor us 2028)

  it "spreads every adjustment in full, and leaves nothing of a change to accrual after going back" $
    forAll (genSmallLimits ruleBook) $ \(SmallLimits _ smallBook) -> forAll genInvoices $ \invoices ->
      let books = expectRight (keepBooks smallBook testCompany AsTheRulesSay invoices 2027)
          changes = [(b.year, b.decision.method, c) | b <- books, Just c <- [b.methodChange]]
          spreadFrom y = [(b.year, i) | b <- books, i <- b.installments, i.changedIn == y]
          -- Either the last year is covered, or the rest came early.
          complete y c = all ((<= 2027) . fst) c.schedule || any (isJust . (.acceleratedBy) . snd) (spreadFrom y)
          backAfter y = take 1 [later | (later, Cash, _) <- changes, later > y]
          early = length [() | b <- books, i <- b.installments, isJust i.acceleratedBy]
       in checkCoverage . cover 5 (early > 0) "brings parts forward" $
            conjoin
              [ conjoin [foldMap ((.amount) . snd) (spreadFrom y) === c.adjustment | (y, _, c) <- changes, complete y c]
              , conjoin [property (all ((<= back) . fst) (spreadFrom y)) | (y, method, _) <- changes, method /= Cash, back <- backAfter y]
              , conjoin [map (.changedIn) (take 1 b.installments) === [b.year] | b <- books, Just c <- [b.methodChange], c.adjustment /= mempty]
              ]

  it "counts every settled invoice exactly once, however often the method changes" $
    forAll (genSmallLimits ruleBook) $ \(SmallLimits _ smallBook) -> forAll genInvoices $ \invoices ->
      forAll (elements [IncludeOnReceipt, Defer]) $ \prepay ->
        let books = expectRight (keepBooks smallBook testCompany {Company.prepayments = prepay} AsTheRulesSay invoices 2027)
            changes = length [() | b <- books, isJust b.methodChange]
            counted = mconcat ([b.amount | y <- books, (_, b) <- y.entries] <> [c.adjustment | y <- books, Just c <- [y.methodChange]])
            expected = foldMap (`netAfterCreditNotes` day 2027 12 31) invoices
         in checkCoverage . cover 40 (changes > 0) "changes method" . cover 10 (changes > 1) "changes more than once" $
              counted === expected
 where
  methodIn = methodFor testCompany
  methodFor :: Company -> Integer -> Map Text IssuedInvoice -> Either RuleError Method
  methodFor c y invoices = (.decision.method) . last <$> keepBooks ruleBook c AsTheRulesSay invoices y
  testIn = testFor testCompany
  testFor :: Company -> Integer -> Map Text IssuedInvoice -> Maybe GrossReceiptsTestResult
  testFor c y invoices = either (const Nothing) ((.decision.receiptsTest) . last) (keepBooks ruleBook c AsTheRulesSay invoices y)

  restDue y = case rulesFor ruleBook us y of
    Right r -> (.restDueOnReturnToCash) =<< r.income.methodChange
    Left e -> error (show e)

  -- The real rules with another rule for a change of method.
  changing change = validBook [r {income = r.income {Rules.methodChange = change <$> r.income.methodChange}} | y <- yearsCovered ruleBook us, Right r <- [rulesFor ruleBook us y]]

  -- Receipts in millions for 2022 and the years after it.
  growing :: [Integer] -> Map Text IssuedInvoice
  growing amounts = Map.fromList [("y" <> key, paidAtOnce y (millions n)) | (key, y, n) <- zip3 ["1", "2", "3", "4", "5"] [2022 ..] amounts]

millions, halfMillions :: Integer -> Money
millions n = dollars (n * 1000000)
halfMillions n = dollars (n * 500000)

-- | Delivered, issued and paid on the same day, so every method agrees on the year.
paidAtOnce :: Integer -> Money -> IssuedInvoice
paidAtOnce y price = i {payments = [Dated d (grossTotal i)]}
 where
  d = day y 6 1
  i = issuedWith d (content d price) []

-- | The real rules with limits so low that small invoices cross them, both ways.
genSmallLimits :: RuleBook -> Gen SmallLimits
genSmallLimits ruleBook = do
  let sets = [r | y <- yearsCovered ruleBook us, Right r <- [rulesFor ruleBook us y]]
  limits <- vectorOf (length sets) (Money <$> choose (1, 8000000))
  pure (SmallLimits limits (validBook (zipWith lower limits sets)))
 where
  lower limit r = r {income = r.income {cashMethod = Map.map (lowerTest limit) r.income.cashMethod}}
  lowerTest limit = \case
    UpTo t -> UpTo (GrossReceiptsTest limit t.averageOverYears t.citation)
    other -> other

data SmallLimits = SmallLimits [Money] RuleBook

instance Show SmallLimits where
  show (SmallLimits limits _) = show limits

genInvoices :: Gen (Map Int IssuedInvoice)
genInvoices = do
  n <- choose (1, 12)
  Map.fromList . zip [1 ..] <$> vectorOf n (settle <$> genIssued `suchThat` fits)
 where
  lastDay = day 2027 12 31
  fits i = i.content.work.to <= lastDay && all (<= day 2027 6 1) (map (.on) i.payments <> map (.on) i.creditNotes)
  settle i
    | outstanding i == mempty = i
    | otherwise = i {payments = i.payments <> [Dated (day 2027 6 1) (outstanding i)]}
