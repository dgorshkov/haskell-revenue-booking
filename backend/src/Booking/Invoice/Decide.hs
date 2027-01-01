-- | Which requests are possible, and the event that each one leads to.
module Booking.Invoice.Decide
  ( Command (..)
  , DecisionContext (..)
  , InvoiceError (..)
  , maxNetTotal
  , maxLineItems
  , decide
  ) where

import Booking.Calendar
import Booking.Invoice
import Booking.Invoice.Event qualified as Event
import Booking.Money
import Booking.Rules
import Booking.TextLimits
import Control.Monad (when)
import Data.Bifunctor (first)
import Data.Foldable (for_)
import Data.Text (Text)
import Data.Time (Day, addGregorianYearsClip)
import Data.Time.Calendar (Year)

data Command
  = SaveDraft Terms
  | Issue
  | Edit Terms
  | DiscardEdit
  | Reissue
  | RecordPayment Money
  | IssueCreditNote CreditNote
  | VoidInvoice Text
  deriving stock (Eq, Show)

-- | What 'decide' needs to know about the world outside the invoice.
data DecisionContext = DecisionContext
  { today :: Day
  , firstYear :: Year
  -- ^ Of the company. Nothing can be dated before it.
  , nextNumber :: InvoiceNumber
  , salesTaxOn :: Day -> Terms -> Either RuleError [LineTaxes]
  -- ^ Taxes for each line of an invoice issued on this day.
  }

data InvoiceError
  = NotADraft
  | NotIssued
  | InvoiceIsVoid
  | NoInvoiceYet
  | NothingToReissue
  | NothingToDiscard
  | NothingChanged
  | AmountNotPositive
  | MoreThanOutstanding Money
  | BelowPaidOrCredited Money
  | AlreadyPaidOrCredited
  | InTheFuture Day
  | BeforeIssueDate Day
  | BeforeItWasSaved Day
  | BeforeLastIssue Day
  | BeforeTheBooksOpened Year
  | WorkEndsBeforeItStarts
  | PaymentDaysNegative
  | -- | Something would happen after this day, the last one that is allowed.
    TooFarAhead Day
  | TotalTooHigh Money
  | CustomerMissing
  | DescriptionMissing
  | ReasonMissing
  | -- | More characters than this.
    TextTooLong Int
  | TooManyLines Int
  | RulesMissing RuleError
  deriving stock (Eq, Show)

-- | Check a request and say what happened, or why it cannot happen.
decide :: DecisionContext -> Day -> Command -> Maybe Invoice -> Either InvoiceError Event.Event
decide context on command current = do
  when (on > context.today) $ Left (InTheFuture on)
  notTooEarly on
  case command of
    SaveDraft terms -> do
      checkContent on terms
      case current of
        Nothing -> Right (Event.Drafted terms)
        Just (Draft saved)
          | saved == Dated on terms -> Left NothingChanged
          | otherwise -> Right (Event.Saved terms)
        Just _ -> Left NotADraft
    Issue -> case current of
      Nothing -> Left NoInvoiceYet
      Just (Draft (Dated saved terms)) -> do
        notBeforeSaved saved
        checkContent on terms
        taxes <- taxFor on terms
        Right (Event.Issued Event.IssueDetails {number = context.nextNumber, terms, taxes})
      Just _ -> Left NotADraft
    Edit terms -> do
      invoice <- requireIssued
      notBeforeLastIssue invoice
      checkContent invoice.issuedOn terms
      let sameAsIssued = terms == invoice.terms
      case invoice.pendingEdit of
        Nothing | sameAsIssued -> Left NothingChanged
        Just edit
          | edit == Dated on terms -> Left NothingChanged
          | sameAsIssued -> notBeforeSaved edit.on *> Right Event.EditDiscarded
        _ -> Right (Event.Edited terms)
    DiscardEdit -> do
      invoice <- requireIssued
      Dated saved _ <- maybe (Left NothingToDiscard) Right invoice.pendingEdit
      notBeforeSaved saved
      Right Event.EditDiscarded
    Reissue -> do
      invoice <- requireIssued
      Dated saved terms <- maybe (Left NothingToReissue) Right invoice.pendingEdit
      notBeforeSaved saved
      checkContent invoice.issuedOn terms
      taxes <- taxFor invoice.issuedOn terms
      when (lineItemsTotal terms <> totalTax taxes < paidOrCredited invoice) $
        Left (BelowPaidOrCredited (paidOrCredited invoice))
      Right (Event.Reissued Event.ReissueDetails {terms, taxes})
    RecordPayment amount -> do
      invoice <- requireIssued
      checkSettlement invoice amount
      Right (Event.PaymentReceived amount)
    IssueCreditNote creditNote -> do
      invoice <- requireIssued
      checkReason creditNote.reason
      checkSettlement invoice creditNote.amount
      Right (Event.Credited creditNote)
    VoidInvoice reason -> do
      invoice <- requireIssued
      checkReason reason
      notBeforeLastIssue invoice
      for_ invoice.pendingEdit $ \edit -> notBeforeSaved edit.on
      when (paidOrCredited invoice /= mempty) $ Left AlreadyPaidOrCredited
      Right (Event.Voided reason)
 where
  taxFor issued terms = first RulesMissing (context.salesTaxOn issued terms)

  checkContent issued terms = do
    checkTerms terms
    notTooEarly (workStarts terms)
    when (max terms.work.to (dueOn issued terms) > latest) $ Left (TooFarAhead latest)

  notBeforeSaved saved = when (on < saved) $ Left (BeforeItWasSaved saved)

  notBeforeLastIssue invoice =
    when (on < invoice.lastIssuedOn) $ Left (BeforeLastIssue invoice.lastIssuedOn)

  latest = addGregorianYearsClip 10 context.today

  notTooEarly date =
    when (yearOf date < context.firstYear) $ Left (BeforeTheBooksOpened context.firstYear)

  requireIssued = case current of
    Nothing -> Left NoInvoiceYet
    Just (Draft _) -> Left NotIssued
    Just (Void _) -> Left InvoiceIsVoid
    Just (Issued invoice)
      | on < invoice.issuedOn -> Left (BeforeIssueDate invoice.issuedOn)
      | otherwise -> Right invoice

  checkSettlement invoice amount = do
    when (amount <= mempty) $ Left AmountNotPositive
    when (amount > outstanding invoice) $ Left (MoreThanOutstanding (outstanding invoice))

-- | The most line items on one invoice.
maxLineItems :: Int
maxLineItems = 100

-- | The highest net total of one invoice.
maxNetTotal :: Money
maxNetTotal = Money 1000000000000

checkTerms :: Terms -> Either InvoiceError ()
checkTerms terms = do
  when (any ((<= mempty) . (.net)) terms.lines) $ Left AmountNotPositive
  when (terms.work.to < terms.work.from) $ Left WorkEndsBeforeItStarts
  when (terms.paymentDays < 0) $ Left PaymentDaysNegative
  when (lineItemsTotal terms > maxNetTotal) $ Left (TotalTooHigh maxNetTotal)
  when (length terms.lines > maxLineItems) $ Left (TooManyLines maxLineItems)
  when (blank terms.customer.name) $ Left CustomerMissing
  when (any (blank . (.description)) terms.lines) $ Left DescriptionMissing
  when (isTooLong terms.customer.name || any (isTooLong . (.description)) terms.lines) $
    Left (TextTooLong maxTextLength)

checkReason :: Text -> Either InvoiceError ()
checkReason reason = do
  when (blank reason) $ Left ReasonMissing
  when (isTooLong reason) $ Left (TextTooLong maxTextLength)
