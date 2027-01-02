module RecognitionByYearSpec (spec) where

import Booking.Invoice
import Booking.Invoice.Decide
import Booking.RecognitionByYear
import Gen
import Support
import Test.Hspec
import Test.QuickCheck

spec :: Spec
spec = do
  it "puts a December job paid in February in different years" $
    recognitionByMethod usTreatment (decemberJob [(day 2025 2 1, RecordPayment (dollars 1100))])
      `shouldBe` RecognitionByMethod
        { cash = RecognitionByYear [YearAmount 2025 (dollars 1000)] mempty
        , accrual = RecognitionByYear [YearAmount 2024 (dollars 1000)] mempty
        }

  it "says what still waits for a payment" $
    (recognitionByMethod usTreatment (decemberJob [(day 2025 2 1, RecordPayment (dollars 550))])).cash
      `shouldBe` RecognitionByYear [YearAmount 2025 (dollars 500)] (dollars 500)

  it "leaves out a year in which nothing is left after a credit note" $
    recognitionByMethod usTreatment (decemberJob [(day 2024 12 21, IssueCreditNote (CreditNote (dollars 1100) "Not delivered"))])
      `shouldBe` RecognitionByMethod {cash = RecognitionByYear [] mempty, accrual = RecognitionByYear [] mempty}

  it "accounts for the whole net total, and nothing waits under accrual" $
    forAll genIssued $ \i -> forAll genTreatment $ \treatment ->
      let both = recognitionByMethod treatment i
          whole byYear = foldMap (.amount) byYear.years <> byYear.awaitingPayment
          net = netAfterCreditNotes i (day 2060 1 1)
       in counterexample (show both) $
            (whole both.cash, whole both.accrual, both.accrual.awaitingPayment) === (net, net, mempty)
 where
  decemberJob = issuedWith (day 2024 12 20) (content (day 2024 12 15) (dollars 1000))
