-- | Shorthand and generators shared by the specs.
module Gen
  ( dollars
  , day
  , noon
  , us
  , canada
  , usTreatment
  , usWithoutDeferral
  , genTreatment
  , validBook
  , software
  , taxRule
  , content
  , testContext
  , run
  , runEvents
  , issuedWith
  , genLife
  , genLive
  , genContent
  ) where

import Booking.Invoice
import Booking.Invoice.Decide
import Booking.Invoice.Event (RecordedEvent (..))
import Booking.Money
import Booking.Recognition (PrepaymentTreatment (..))
import Booking.Rules
import Data.List.NonEmpty (NonEmpty (..))
import Data.List.NonEmpty qualified as NonEmpty
import Data.Scientific (Scientific)
import Data.Text (Text)
import Data.Time
import Test.QuickCheck hiding (replay)

dollars :: Integer -> Money
dollars n = Money (n * 100)

day :: Integer -> Int -> Int -> Day
day = fromGregorian

noon :: Day -> UTCTime
noon d = UTCTime d (12 * 60 * 60)

us :: Jurisdiction
us = Jurisdiction "US"

canada :: Jurisdiction
canada = Jurisdiction "CA"

-- | Accrual in the US, for a company that defers prepayments and for one that does not.
usTreatment, usWithoutDeferral :: PrepaymentTreatment
usTreatment = PrepaymentTreatment {dueCountsAsReceived = True, deferral = UntilEndOfNextYear}
usWithoutDeferral = PrepaymentTreatment {dueCountsAsReceived = True, deferral = NoDeferral}

-- | Accrual under any rules, those of the US and others.
genTreatment :: Gen PrepaymentTreatment
genTreatment = PrepaymentTreatment <$> arbitrary <*> elements [minBound ..]

-- | A rule book made for a test. Mistakes in it are mistakes in the test.
validBook :: [RuleSet] -> RuleBook
validBook = either (error . show) id . makeRuleBook

software :: Category
software = Category "software"

-- | A tax on software for customers in California, with one rate for all of 2025.
taxRule :: Text -> Scientific -> SalesTaxRule
taxRule name basisPoints =
  SalesTaxRule
    { name
    , region = Region "CA"
    , regionName = "California"
    , category = software
    , categoryName = "Cloud software"
    , decidedBy = InvoiceDate
    , rates = [RatePeriod {from = day 2025 1 1, to = day 2025 12 31, basisPoints}]
    , citation = Citation "test" ""
    }

-- | One line item of software, delivered on one day, due in 30 days.
content :: Day -> Money -> InvoiceContent
content on price =
  InvoiceContent
    { customer = Customer "Acme" (Region "CA")
    , work = Work on on
    , lines = LineItem "Work" software price :| []
    , paymentDays = 30
    }

-- | A world where every line item is taxed at 10%.
testContext :: Day -> DecisionContext
testContext now =
  DecisionContext
    { today = now
    , firstYear = 2019
    , nextNumber = InvoiceNumber "2025-0001"
    , salesTaxOn = \on t ->
        Right [LineTaxes [LineTax "Sales tax" 1000 (share (1 / 10) l.net) on (Citation "test" "")] | l <- NonEmpty.toList t.lines]
    }

-- | Send requests to an invoice one after another and return its final state.
run :: DecisionContext -> [(Day, Command)] -> Either InvoiceError Invoice
run context requests = do
  events <- runEvents context requests
  either (error . show) Right (replay events)

runEvents :: DecisionContext -> [(Day, Command)] -> Either InvoiceError [RecordedEvent]
runEvents context = go []
 where
  go done [] = Right done
  go done ((on, command) : rest) = do
    event <- decide context on command (either (const Nothing) Just (replay done))
    go (done <> [RecordedEvent on (noon on) event]) rest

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
genLive :: Gen IssuedInvoice
genLive = (replay <$> genLife) `suchThatMap` \case
  Right (Issued i) -> Just i
  _ -> Nothing

-- | An invoice issued on this day, followed by further requests. Tax is 10%.
issuedWith :: Day -> InvoiceContent -> [(Day, Command)] -> IssuedInvoice
issuedWith on t later = case run (testContext (day 2040 1 1)) ((on, SaveDraft t) : (on, Issue) : later) of
  Right (Issued i) -> i
  other -> error (show other)
