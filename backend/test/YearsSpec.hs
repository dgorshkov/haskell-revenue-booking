module YearsSpec (spec) where

import Booking.Invoice
import Booking.Money
import Booking.Recognition
import Booking.Years
import Gen
import Test.Hspec
import Test.QuickCheck

spec :: Spec
spec = do
  it "puts a December job paid in February in different years" $
    byMethod DeferToNextYear (decemberJob [(day 2025 2 1, RecordPayment (dollars 1100))])
      `shouldBe` ByMethod
        { cash = Spread [YearAmount 2025 (dollars 1000)] mempty
        , accrual = Spread [YearAmount 2024 (dollars 1000)] mempty
        }

  it "says what still waits for a payment" $
    (byMethod DeferToNextYear (decemberJob [(day 2025 2 1, RecordPayment (dollars 550))])).cash
      `shouldBe` Spread [YearAmount 2025 (dollars 500)] (dollars 500)

  it "leaves out a year in which nothing is left after a credit" $
    byMethod DeferToNextYear (decemberJob [(day 2024 12 21, GiveCredit (Credit (dollars 1100) "Not delivered"))])
      `shouldBe` ByMethod {cash = Spread [] mempty, accrual = Spread [] mempty}

  it "accounts for the whole price, and nothing waits under accrual" $
    forAll genLive $ \i -> forAll (elements [IncludeOnReceipt, DeferToNextYear]) $ \prepayments ->
      let both = byMethod prepayments i
          whole spread = foldMap (.amount) spread.years <> spread.waiting
          price = priceAfterCredits i (day 2060 1 1)
       in counterexample (show both) $
            (whole both.cash, whole both.accrual, both.accrual.waiting) === (price, price, mempty)
 where
  decemberJob = issuedWith (day 2024 12 20) (terms (day 2024 12 15) (dollars 1000))
