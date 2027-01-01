-- | Shorthand for the specs, and a small world where everything is simple: one company,
-- one tax of 10% and no surprises.
module Support
  ( expectRight

    -- * Shorthand
  , dollars
  , day
  , noon
  , us
  , canada
  , usTreatment
  , usWithoutDeferral
  , software

    -- * A company and its rules
  , testCompany
  , validBook
  , taxRule

    -- * Invoices
  , content
  , testContext
  , run
  , runEvents
  , issuedWith
  ) where

import Booking.Company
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
import GHC.Stack (HasCallStack)

-- | For what cannot fail in a test unless the test itself is wrong.
expectRight :: (HasCallStack, Show e) => Either e a -> a
expectRight = either (error . show) id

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

-- | A US corporation from 2019 on that would like to use cash, and defers prepayments.
testCompany :: Company
testCompany =
  Company
    { name = "Test"
    , about = ""
    , jurisdiction = us
    , kind = Corporation
    , startedIn = 2019
    , wants = CashBasis
    , prepayments = Defer
    }

-- | A rule book made for a test. Mistakes in it are mistakes in the test.
validBook :: [RuleSet] -> RuleBook
validBook = expectRight . makeRuleBook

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
  pure (expectRight (replay events))

runEvents :: DecisionContext -> [(Day, Command)] -> Either InvoiceError [RecordedEvent]
runEvents context = go []
 where
  go done [] = Right done
  go done ((on, command) : rest) = do
    event <- decide context on command (either (const Nothing) Just (replay done))
    go (done <> [RecordedEvent on (noon on) event]) rest

-- | An invoice issued on this day, followed by further requests. Tax is 10%.
issuedWith :: Day -> InvoiceContent -> [(Day, Command)] -> IssuedInvoice
issuedWith on t later = case run (testContext (day 2040 1 1)) ((on, SaveDraft t) : (on, Issue) : later) of
  Right (Issued i) -> i
  other -> error (show other)
