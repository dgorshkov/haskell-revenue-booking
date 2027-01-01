module SummarySpec (spec) where

import Booking.Invoice hiding (Invoice (..))
import Booking.Invoice.Decide
import Booking.Summary
import Data.Time (Day)
import Gen
import Test.Hspec

spec :: Spec
spec = do
  it "shows a draft without number, dates or tax" $
    at (day 2025 1 1) []
      `shouldBe` Summary
        { status = Draft
        , number = Nothing
        , customer = "Acme"
        , issuedOn = Nothing
        , dueOn = Nothing
        , netTotal = dollars 1000
        , salesTaxTotal = mempty
        , grossTotal = dollars 1000
        , outstanding = dollars 1000
        , hasPendingEdit = False
        }

  it "shows what is left to pay on an issued invoice" $
    at (day 2025 1 20) [issue, pay (dollars 100)]
      `shouldBe` Summary
        { status = PartlySettled
        , number = Just (InvoiceNumber "2025-0001")
        , customer = "Acme"
        , issuedOn = Just (day 2025 1 1)
        , dueOn = Just (day 2025 1 31)
        , netTotal = dollars 1000
        , salesTaxTotal = dollars 100
        , grossTotal = dollars 1100
        , outstanding = dollars 1000
        , hasPendingEdit = False
        }

  it "is partly settled by a credit note as well as by a payment" $
    (at (day 2025 1 20) [issue, (day 2025 1 10, IssueCreditNote (CreditNote (dollars 100) "Late"))]).status `shouldBe` PartlySettled

  it "is overdue from the day after the due date until it is settled" $ do
    (at (day 2025 1 31) [issue]).status `shouldBe` Unpaid
    (at (day 2025 2 1) [issue]).status `shouldBe` Overdue
    (at (day 2025 2 1) [issue, pay (dollars 100)]).status `shouldBe` Overdue
    (at (day 2025 2 1) [issue, pay (dollars 1100)]).status `shouldBe` Settled

  it "owes nothing once it is void" $ do
    let s = at (day 2025 3 1) [issue, (day 2025 1 2, VoidInvoice "mistake")]
    (s.status, s.outstanding) `shouldBe` (Void, mempty)

  it "says when an edit has not reached the customer" $
    (at (day 2025 1 5) [issue, (day 2025 1 2, Edit basic {paymentDays = 60})]).hasPendingEdit `shouldBe` True
 where
  at :: Day -> [(Day, Command)] -> Summary
  at today requests =
    either (error . show) (summarize today) (run (testContext (day 2030 1 1)) ((day 2025 1 1, SaveDraft basic) : requests))
  basic = content (day 2025 1 1) (dollars 1000)
  issue = (day 2025 1 1, Issue)
  pay amount = (day 2025 1 10, RecordPayment amount)
