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
  = SaveDraft InvoiceContent
  | Issue
  | Edit InvoiceContent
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
  , salesTaxOn :: Day -> InvoiceContent -> Either RuleError [LineTaxes]
  -- ^ Taxes for each line item of an invoice issued on this day.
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
  | TooManyLineItems Int
  | RulesMissing RuleError
  deriving stock (Eq, Show)

-- | Check a request and say what happened, or why it cannot happen.
decide :: DecisionContext -> Day -> Command -> Maybe Invoice -> Either InvoiceError Event.Event
decide context on command current = do
  when (on > context.today) $ Left (InTheFuture on)
  notTooEarly on
  case command of
    SaveDraft content -> do
      checkContent on content
      case current of
        Nothing -> Right (Event.Drafted content)
        Just (Draft draft)
          | draft == Dated on content -> Left NothingChanged
          | otherwise -> Right (Event.Saved content)
        Just _ -> Left NotADraft
    Issue -> case current of
      Nothing -> Left NoInvoiceYet
      Just (Draft (Dated savedOn content)) -> do
        notBeforeSaved savedOn
        checkContent on content
        taxes <- taxFor on content
        Right (Event.Issued Event.IssueDetails {number = context.nextNumber, content, taxes})
      Just _ -> Left NotADraft
    Edit content -> do
      invoice <- requireIssued
      notBeforeLastIssue invoice
      checkContent invoice.issuedOn content
      let sameAsIssued = content == invoice.content
      case invoice.pendingEdit of
        Nothing | sameAsIssued -> Left NothingChanged
        Just edit
          | edit == Dated on content -> Left NothingChanged
          | sameAsIssued -> notBeforeSaved edit.on *> Right Event.EditDiscarded
        _ -> Right (Event.Edited content)
    DiscardEdit -> do
      invoice <- requireIssued
      Dated savedOn _ <- maybe (Left NothingToDiscard) Right invoice.pendingEdit
      notBeforeSaved savedOn
      Right Event.EditDiscarded
    Reissue -> do
      invoice <- requireIssued
      Dated savedOn content <- maybe (Left NothingToReissue) Right invoice.pendingEdit
      notBeforeSaved savedOn
      checkContent invoice.issuedOn content
      taxes <- taxFor invoice.issuedOn content
      when (lineItemsTotal content <> totalTax taxes < paidOrCredited invoice) $
        Left (BelowPaidOrCredited (paidOrCredited invoice))
      Right (Event.Reissued Event.ReissueDetails {content, taxes})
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
  taxFor issuedOn content = first RulesMissing (context.salesTaxOn issuedOn content)

  checkContent issuedOn content = do
    checkInvoiceContent content
    notTooEarly (workStarts content)
    when (max content.work.to (dueOn issuedOn content) > latest) $ Left (TooFarAhead latest)

  notBeforeSaved savedOn = when (on < savedOn) $ Left (BeforeItWasSaved savedOn)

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

checkInvoiceContent :: InvoiceContent -> Either InvoiceError ()
checkInvoiceContent content = do
  when (any ((<= mempty) . (.net)) content.lines) $ Left AmountNotPositive
  when (content.work.to < content.work.from) $ Left WorkEndsBeforeItStarts
  when (content.paymentDays < 0) $ Left PaymentDaysNegative
  when (lineItemsTotal content > maxNetTotal) $ Left (TotalTooHigh maxNetTotal)
  when (length content.lines > maxLineItems) $ Left (TooManyLineItems maxLineItems)
  when (blank content.customer.name) $ Left CustomerMissing
  when (any (blank . (.description)) content.lines) $ Left DescriptionMissing
  when (isTooLong content.customer.name || any (isTooLong . (.description)) content.lines) $
    Left (TextTooLong maxTextLength)

checkReason :: Text -> Either InvoiceError ()
checkReason reason = do
  when (blank reason) $ Left ReasonMissing
  when (isTooLong reason) $ Left (TextTooLong maxTextLength)
