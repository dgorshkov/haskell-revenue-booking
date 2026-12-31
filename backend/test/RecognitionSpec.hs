module RecognitionSpec (spec) where

import Booking.Invoice
import Booking.Money
import Booking.Recognition
import Data.Time (Day, addDays)
import Data.Time.Calendar (toGregorian)
import Data.Map.Strict qualified as Map
import Gen
import Test.Hspec
import Test.QuickCheck

accrual :: Method
accrual = Accrual IncludeOnReceipt

spec :: Spec
spec = do
  describe "cash method" $ do
    it "counts income in the year the money arrives" $
      byYear Cash (decemberJob [(day 2025 2 10, RecordPayment (dollars 1100))])
        `shouldBe` [(2025, dollars 1000)]

    it "splits a part payment between revenue and tax" $
      bookings Cash (decemberJob [(day 2025 2 10, RecordPayment (dollars 550))])
        `shouldBe` [Booking (day 2025 2 10) (dollars 500) PaymentArrived]

    it "counts nothing while nothing is paid" $
      bookings Cash (decemberJob []) `shouldBe` []

  describe "accrual method" $ do
    it "counts income when the work is done, paid or not" $ do
      bookings accrual (decemberJob [(day 2025 2 10, RecordPayment (dollars 1100))])
        `shouldBe` [Booking (day 2024 12 15) (dollars 1000) WorkDone]
      bookings accrual (decemberJob [])
        `shouldBe` [Booking (day 2024 12 15) (dollars 1000) WorkDone]

    it "counts income earlier when payment falls due before the work" $
      bookings accrual (live (day 2024 12 1) (terms (day 2025 1 20) (dollars 1000)) {paymentDays = 14} [])
        `shouldBe` [Booking (day 2024 12 15) (dollars 1000) PaymentFellDue]

    it "counts a deposit when it arrives, and the rest when the work is done" $
      bookings accrual (live (day 2024 12 1) (terms (day 2025 1 20) (dollars 1000)) {paymentDays = 60} [(day 2024 12 5, RecordPayment (dollars 440))])
        `shouldBe` [ Booking (day 2024 12 5) (dollars 400) PaymentArrived
                   , Booking (day 2025 1 20) (dollars 600) WorkDone
                   ]

    it "does not look at the issue date" $
      byYear accrual (live (day 2025 1 9) (terms (day 2024 12 15) (dollars 1000)) [])
        `shouldBe` [(2024, dollars 1000)]

    it "earns a service period month by month" $
      bookings accrual (live (day 2025 1 1) (over (day 2025 1 1) (day 2025 3 31) (dollars 900)) {paymentDays = 120} [])
        `shouldBe` [ Booking (day 2025 1 31) (dollars 310) WorkDone
                   , Booking (day 2025 2 28) (dollars 280) WorkDone
                   , Booking (day 2025 3 31) (dollars 310) WorkDone
                   ]

  describe "credits" $ do
    it "reduce accrual income on the day they are given, not in the past" $
      byYear accrual (decemberJob [(day 2025 3 1, GiveCredit (Credit (dollars 220) "late"))])
        `shouldBe` [(2024, dollars 1000), (2025, dollars (-200))]

    it "never appear in cash income, because that money never came" $
      byYear Cash (decemberJob [(day 2025 3 1, GiveCredit (Credit (dollars 220) "late")), (day 2025 3 2, RecordPayment (dollars 880))])
        `shouldBe` [(2025, dollars 800)]

  describe "every invoice" $ do
    it "is counted completely, to the cent, once it is settled" $
      forAll genLive $ \i -> forAll genMethod $ \method ->
        let paid = settleOn (day 2039 1 1) i
         in counted method paid === priceAfterCredits paid farFuture

    it "is counted completely under accrual even if it is never paid" $
      forAll genLive $ \i ->
        counted accrual i === priceAfterCredits i farFuture

    it "has bookings that agree with the amount counted by any day" $
      forAll genLive $ \i -> forAll genMethod $ \method -> forAll (choose (0, 4000)) $ \n ->
        let d = addDays n (day 2020 1 1)
         in mconcat [b.amount | b <- bookings method i, b.on <= d] === countedBy method i d

    it "never has an empty booking" $
      forAll genLive $ \i -> forAll genMethod $ \method ->
        all ((/= mempty) . (.amount)) (bookings method i)
 where
  decemberJob = live (day 2024 12 20) (terms (day 2024 12 15) (dollars 1000))
  farFuture = day 2060 1 1
  counted method i = mconcat [b.amount | b <- bookings method i]
  genMethod = elements [Cash, accrual]

over :: Day -> Day -> Money -> Terms
over a b price = (terms a price) {work = Work a b}

-- | An invoice issued on this day, followed by further requests. Tax is 10%.
live :: Day -> Terms -> [(Day, Command)] -> LiveInvoice
live issued t later = case run (testContext (day 2040 1 1)) ((issued, SaveDraft t) : (issued, Issue) : later) of
  Right (Live i) -> i
  other -> error (show other)

settleOn :: Day -> LiveInvoice -> LiveInvoice
settleOn d i
  | outstanding i == mempty = i
  | otherwise = i {payments = i.payments <> [Dated d (outstanding i)]}

byYear :: Method -> LiveInvoice -> [(Integer, Money)]
byYear method i = Map.toList (Map.fromListWith (<>) [(y, b.amount) | b <- bookings method i, let (y, _, _) = toGregorian b.on])
