module RecognitionSpec (spec) where

import Booking.Invoice
import Booking.Invoice.Decide
import Booking.Money
import Booking.Recognition
import Booking.Rules (Deferral (..))
import Control.Exception (evaluate)
import Data.Map.Strict qualified as Map
import Data.Time (Day, addDays)
import Data.Time.Calendar (toGregorian)
import Gen
import Support
import System.Timeout (timeout)
import Test.Hspec
import Test.QuickCheck

accrual :: Method
accrual = Accrual usWithoutDeferral

deferral :: Method
deferral = Accrual usTreatment

untilEarned :: Method
untilEarned = Accrual PrepaymentTreatment {dueCountsAsReceived = False, deferral = UntilEarned}

spec :: Spec
spec = do
  describe "cash method" $ do
    it "counts income in the year the money arrives" $
      byYear Cash (decemberJob [(day 2025 2 10, RecordPayment (dollars 1100))])
        `shouldBe` [(2025, dollars 1000)]

    it "splits a part payment between revenue and tax" $
      revenueEntries Cash (decemberJob [(day 2025 2 10, RecordPayment (dollars 550))])
        `shouldBe` [RevenueEntry (day 2025 2 10) (dollars 500) PaymentReceived]

    it "counts all of what is left once nothing is owed, also when a credit note splits at half a cent" $
      -- 0.05 and 0.01 tax. Half of it is credited: 2.5 cents of the net total, which become 3.
      revenueEntries Cash (issuedWith (day 2025 1 1) (content (day 2025 1 1) (Money 5)) [(day 2025 1 5, IssueCreditNote (CreditNote (Money 3) "late")), (day 2025 1 9, RecordPayment (Money 3))])
        `shouldBe` [RevenueEntry (day 2025 1 9) (Money 2) PaymentReceived]

    it "counts nothing while nothing is paid" $
      revenueEntries Cash (decemberJob []) `shouldBe` []

  describe "accrual method" $ do
    it "counts income when the work is done, paid or not" $ do
      revenueEntries accrual (decemberJob [(day 2025 2 10, RecordPayment (dollars 1100))])
        `shouldBe` [RevenueEntry (day 2024 12 15) (dollars 1000) WorkDone]
      revenueEntries accrual (decemberJob [])
        `shouldBe` [RevenueEntry (day 2024 12 15) (dollars 1000) WorkDone]

    it "counts income earlier when payment falls due before the work" $
      revenueEntries accrual (issuedWith (day 2024 12 1) (content (day 2025 1 20) (dollars 1000)) {paymentDays = 14} [])
        `shouldBe` [RevenueEntry (day 2024 12 15) (dollars 1000) PaymentFellDue]

    it "takes work of a thousand years in its stride" $ do
      -- Not one that can be made today, but an older version may have stored it.
      let i =
            IssuedInvoice
              { number = InvoiceNumber "2025-0001"
              , issuedOn = day 2025 1 1
              , lastIssuedOn = day 2025 1 1
              , content = over (day 2025 1 1) (day 3024 12 31) (dollars 1000000)
              , taxes = []
              , pendingEdit = Nothing
              , payments = []
              , creditNotes = []
              }
      finished <- timeout 2000000 (evaluate (length (revenueEntries untilEarned i)))
      finished `shouldBe` Just 12000

    it "counts a deposit when it arrives, and the rest when the work is done" $
      revenueEntries accrual (issuedWith (day 2024 12 1) (content (day 2025 1 20) (dollars 1000)) {paymentDays = 60} [(day 2024 12 5, RecordPayment (dollars 440))])
        `shouldBe` [ RevenueEntry (day 2024 12 5) (dollars 400) PaymentReceived
                   , RevenueEntry (day 2025 1 20) (dollars 600) WorkDone
                   ]

    it "does not look at the issue date" $
      byYear accrual (issuedWith (day 2025 1 9) (content (day 2024 12 15) (dollars 1000)) [])
        `shouldBe` [(2024, dollars 1000)]

    it "earns a service period month by month" $
      revenueEntries accrual (issuedWith (day 2025 1 1) (over (day 2025 1 1) (day 2025 3 31) (dollars 900)) {paymentDays = 120} [])
        `shouldBe` [ RevenueEntry (day 2025 1 31) (dollars 310) WorkDone
                   , RevenueEntry (day 2025 2 28) (dollars 280) WorkDone
                   , RevenueEntry (day 2025 3 31) (dollars 310) WorkDone
                   ]

  describe "prepayments" $ do
    -- Treas. Reg. 1.451-8(d)(8), Example 2: a two-year contract for internet
    -- access, paid in full on the day it starts, 1 September 2021.
    let twoYears = over (day 2021 9 1) (day 2023 8 31) (dollars 7300)
        paidUpFront = issuedWith (day 2021 9 1) twoYears [(day 2021 9 1, RecordPayment (dollars 8030))]

    it "defer what is not earned, but only to the next year (the regulation's example)" $
      byYear deferral paidUpFront `shouldBe` [(2021, dollars 1220), (2022, dollars 6080)]

    it "book the rest at the end of the next year, with its own reason" $
      last (revenueEntries deferral paidUpFront)
        `shouldBe` RevenueEntry (day 2022 12 31) (dollars (6080 - 3650) <> dollars 310) DeferralEnded

    it "count in full on receipt when the company does not defer" $
      byYear accrual paidUpFront `shouldBe` [(2021, dollars 7300)]

    it "split a one-year plan between two years by days" $
      byYear deferral (issuedWith (day 2024 10 1) (over (day 2024 10 1) (day 2025 9 30) (dollars 3650)) [])
        `shouldBe` [(2024, dollars 920), (2025, dollars 2730)]

    it "include money that is due but not paid" $
      byYear deferral (issuedWith (day 2021 9 1) twoYears [])
        `shouldBe` [(2021, dollars 1220), (2022, dollars 6080)]

    it "wait for delivery when that is in the next year" $
      revenueEntries deferral (issuedWith (day 2024 12 1) (content (day 2025 3 10) (dollars 1000)) {paymentDays = 0} [])
        `shouldBe` [RevenueEntry (day 2025 3 10) (dollars 1000) WorkDone]

    it "do not wait for delivery beyond the next year" $
      revenueEntries deferral (issuedWith (day 2024 12 1) (content (day 2027 3 10) (dollars 1000)) {paymentDays = 0} [])
        `shouldBe` [RevenueEntry (day 2025 12 31) (dollars 1000) DeferralEnded]

    it "have no effect under the cash method" $
      byYear Cash paidUpFront `shouldBe` [(2021, dollars 7300)]

    it "never count later than one year after inclusion on receipt would, and never earlier" $
      forAll genIssued $ \i -> forAll (choose (2020, 2035)) $ \y ->
        let end n = day n 12 31
            withoutCredits = i {creditNotes = []}
            deferred n = recognizedThrough deferral withoutCredits (end n)
            included n = recognizedThrough accrual withoutCredits (end n)
         in deferred y <= included y .&&. included y <= deferred (y + 1)

  describe "prepayments that may wait until they are earned" $ do
    let threeYears = over (day 2025 7 1) (day 2028 6 30) (dollars 36000)
        paidUpFront = issuedWith (day 2025 7 1) threeYears [(day 2025 7 1, RecordPayment (dollars 39600))]

    it "are spread over all years of a long plan" $
      byYear untilEarned paidUpFront
        `shouldBe` [(2025, Money 604380), (2026, Money 1198905), (2027, Money 1198905), (2028, Money 597810)]

    it "count sooner where they may only wait until the end of the next year" $
      byYear deferral paidUpFront `shouldBe` [(2025, Money 604380), (2026, Money 2995620)]

    it "never count because a year has ended" $
      map (.cause) (revenueEntries untilEarned paidUpFront) `shouldSatisfy` all (== WorkDone)

  describe "money that is due but not paid" $ do
    let early = issuedWith (day 2024 12 1) (content (day 2027 3 10) (dollars 1000)) {paymentDays = 14}
        onlyWhenPaid = Accrual . PrepaymentTreatment False

    it "counts nothing before the work is done, where only money that arrived counts" $ do
      revenueEntries (onlyWhenPaid NoDeferral) (early []) `shouldBe` [RevenueEntry (day 2027 3 10) (dollars 1000) WorkDone]
      revenueEntries (onlyWhenPaid UntilEndOfNextYear) (early [])
        `shouldBe` [RevenueEntry (day 2027 3 10) (dollars 1000) WorkDone]

    it "counts when it is paid, for a company that does not defer" $
      revenueEntries (onlyWhenPaid NoDeferral) (early [(day 2025 2 1, RecordPayment (dollars 550))])
        `shouldBe` [RevenueEntry (day 2025 2 1) (dollars 500) PaymentReceived, RevenueEntry (day 2027 3 10) (dollars 500) WorkDone]

  describe "credit notes" $ do
    it "reduce accrual income on the day they are given, not in the past" $
      byYear accrual (decemberJob [(day 2025 3 1, IssueCreditNote (CreditNote (dollars 220) "late"))])
        `shouldBe` [(2024, dollars 1000), (2025, dollars (-200))]

    it "book nothing when they only lower a part that was not counted yet" $
      revenueEntries accrual (issuedWith (day 2025 1 1) (content (day 2025 6 1) (dollars 1000)) {paymentDays = 200} [(day 2025 2 1, RecordPayment (dollars 550)), (day 2025 3 1, IssueCreditNote (CreditNote (dollars 220) "late"))])
        `shouldBe` [ RevenueEntry (day 2025 2 1) (dollars 500) PaymentReceived
                   , RevenueEntry (day 2025 6 1) (dollars 300) WorkDone
                   ]

    it "never appear in cash income, because that money never came" $
      byYear Cash (decemberJob [(day 2025 3 1, IssueCreditNote (CreditNote (dollars 220) "late")), (day 2025 3 2, RecordPayment (dollars 880))])
        `shouldBe` [(2025, dollars 800)]

  describe "every invoice" $ do
    it "is counted completely, to the cent, once it is settled" $
      forAll genIssued $ \i -> forAll genMethod $ \method ->
        let paid = settleOn (day 2039 1 1) i
         in counted method paid === netAfterCreditNotes paid farFuture

    it "is counted completely under accrual even if it is never paid" $
      forAll genIssued $ \i -> forAll (Accrual <$> genTreatment) $ \method ->
        counted method i === netAfterCreditNotes i farFuture

    it "has entries that agree with the amount counted by any day" $
      forAll genIssued $ \i -> forAll genMethod $ \method -> forAll (choose (0, 4000)) $ \n ->
        let d = addDays n (day 2020 1 1)
         in mconcat [b.amount | b <- revenueEntries method i, b.on <= d] === recognizedThrough method i d

    it "has entries that match what happened that day" $
      forAll genIssued $ \i -> forAll genMethod $ \method ->
        let happened b = case b.cause of
              PaymentReceived -> b.on `elem` map (.on) i.payments
              CreditNoteIssued -> b.on `elem` map (.on) i.creditNotes
              PaymentFellDue -> b.on == dueOn i.issuedOn i.content
              WorkDone -> i.content.work.from <= b.on && b.on <= i.content.work.to
              DeferralEnded -> let (_, m, d) = toGregorian b.on in (m, d) == (12, 31)
         in conjoin [counterexample (show b) (happened b) | b <- revenueEntries method i]

    it "never has an empty entry" $
      forAll genIssued $ \i -> forAll genMethod $ \method ->
        all ((/= mempty) . (.amount)) (revenueEntries method i)
 where
  decemberJob = issuedWith (day 2024 12 20) (content (day 2024 12 15) (dollars 1000))
  farFuture = day 2060 1 1
  counted method i = mconcat [b.amount | b <- revenueEntries method i]
  genMethod = oneof [pure Cash, Accrual <$> genTreatment]

over :: Day -> Day -> Money -> InvoiceContent
over a b price = (content a price) {work = Work a b}

settleOn :: Day -> IssuedInvoice -> IssuedInvoice
settleOn d i
  | outstanding i == mempty = i
  | otherwise = i {payments = i.payments <> [Dated d (outstanding i)]}

byYear :: Method -> IssuedInvoice -> [(Integer, Money)]
byYear method i = Map.toList (Map.fromListWith (<>) [(y, b.amount) | b <- revenueEntries method i, let (y, _, _) = toGregorian b.on])
