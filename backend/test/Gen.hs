-- | Random invoices and rules for the property tests.
module Gen
  ( genTreatment
  , genContent
  , genLife
  , genIssued
  ) where

import Booking.Invoice
import Booking.Invoice.Decide
import Booking.Invoice.Event (RecordedEvent (..))
import Booking.Money
import Booking.Recognition (PrepaymentTreatment (..))
import Booking.Rules
import Data.List.NonEmpty (NonEmpty (..))
import Data.List.NonEmpty qualified as NonEmpty
import Data.Time
import Support
import Test.QuickCheck hiding (replay)

-- | Accrual under any rules, those of the US and others.
genTreatment :: Gen PrepaymentTreatment
genTreatment = PrepaymentTreatment <$> arbitrary <*> elements [minBound ..]

genDay :: Day -> Day -> Gen Day
genDay a b = (`addDays` a) <$> choose (0, diffDays b a)

genContent :: Gen InvoiceContent
genContent = do
  start <- genDay (day 2020 1 1) (day 2025 12 31)
  len <- frequency [(2, pure 0), (2, choose (27, 92)), (2, pure 364), (1, choose (365, 1100))]
  prices <- resize 3 (listOf1 (Money <$> choose (1, 5000000)))
  region <- elements ["CA", "MD", "WA", "IL-CHI"]
  category <- elements ["software", "itServices"]
  days <- elements [0, 14, 30, 60]
  let lineItem = LineItem "Work" (Category category)
  pure
    InvoiceContent
      { customer = Customer "Acme" (Region region)
      , work = Work start (addDays len start)
      , lines = maybe (lineItem (Money 1) :| []) (fmap lineItem) (NonEmpty.nonEmpty prices)
      , paymentDays = days
      }

-- | A random but possible life of an invoice: requests are made at random and
-- the ones that are refused are dropped.
genLife :: Gen [RecordedEvent]
genLife = do
  first <- genContent
  start <- genDay (day 2020 1 1) (day 2025 12 31)
  requests <- resize 8 (listOf (genRequest first))
  gaps <- infiniteListOf (choose (0, 120))
  let days = scanl (flip addDays) start gaps
      go done [] = done
      go done ((on, command) : rest) =
        case decide (testContext (day 2040 1 1)) on command (either (const Nothing) Just (replay done)) of
          Right event -> go (done <> [RecordedEvent on (noon on) event]) rest
          Left _ -> go done rest
  pure (go [] (zip days (SaveDraft first : Issue : requests)))
 where
  genRequest first =
    frequency
      [ (6, RecordPayment . Money <$> choose (1, 6000000))
      , (2, RecordPayment . (`share` lineItemsTotal first) <$> elements [1 / 4, 1 / 3, 1 / 2, 1, 11 / 10])
      , (2, IssueCreditNote . (`CreditNote` "discount") . Money <$> choose (1, 1000000))
      , (2, Edit <$> genContent)
      , (2, pure Reissue)
      , (1, pure DiscardEdit)
      , (1, pure (VoidInvoice "mistake"))
      ]

-- | A random invoice that has been issued and not voided.
genIssued :: Gen IssuedInvoice
genIssued = (replay <$> genLife) `suchThatMap` \case
  Right (Issued i) -> Just i
  _ -> Nothing
