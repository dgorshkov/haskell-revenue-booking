-- | Which requests are possible, and the event that each one leads to.
module Booking.Invoice.Decide
  ( Command (..)
  , Context (..)
  , InvoiceError (..)
  , mostPerInvoice
  , mostLines
  , decide
  ) where

import Booking.Calendar
import Booking.Invoice
import Booking.Invoice.Event
import Booking.Money
import Booking.Rules
import Booking.Texts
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
  | GiveCredit Credit
  | VoidInvoice Text
  deriving stock (Eq, Show)

-- | What 'decide' needs to know about the world outside the invoice.
data Context = Context
  { today :: Day
  , booksOpenedIn :: Year
  -- ^ The company's first year. Nothing can be dated before it.
  , nextNumber :: InvoiceNumber
  , taxOn :: Day -> Terms -> Either RuleError [LineTaxes]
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
  | BelowWhatIsSettled Money
  | AlreadySettledInPart
  | InTheFuture Day
  | BeforeIssueDate Day
  | BeforeItWasSaved Day
  | BeforeLatestVersion Day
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
decide :: Context -> Day -> Command -> Maybe Invoice -> Either InvoiceError Event
decide context on command current = do
  when (on > context.today) $ Left (InTheFuture on)
  notTooEarly on
  case command of
    SaveDraft terms -> do
      accept on terms
      case current of
        Nothing -> Right (Drafted terms)
        Just (Draft saved)
          | saved == Dated on terms -> Left NothingChanged
          | otherwise -> Right (Saved terms)
        Just _ -> Left NotADraft
    Issue -> case current of
      Nothing -> Left NoInvoiceYet
      Just (Draft (Dated saved terms)) -> do
        notBefore saved
        accept on terms
        taxes <- taxFor on terms
        Right (Issued IssuedAs {number = context.nextNumber, terms, taxes})
      Just _ -> Left NotADraft
    Edit terms -> do
      invoice <- live
      notBeforeVersion invoice
      accept invoice.issuedOn terms
      let asTheCustomerHasIt = terms == invoice.terms
      case invoice.pendingEdit of
        Nothing | asTheCustomerHasIt -> Left NothingChanged
        Just edit
          | edit == Dated on terms -> Left NothingChanged
          | asTheCustomerHasIt -> notBefore edit.on *> Right EditDiscarded
        _ -> Right (Edited terms)
    DiscardEdit -> do
      invoice <- live
      Dated saved _ <- maybe (Left NothingToDiscard) Right invoice.pendingEdit
      notBefore saved
      Right EditDiscarded
    Reissue -> do
      invoice <- live
      Dated saved terms <- maybe (Left NothingToReissue) Right invoice.pendingEdit
      notBefore saved
      accept invoice.issuedOn terms
      taxes <- taxFor invoice.issuedOn terms
      when (netTotal terms <> totalTax taxes < settled invoice) $
        Left (BelowWhatIsSettled (settled invoice))
      Right (Reissued ReissuedAs {terms, taxes})
    RecordPayment amount -> do
      invoice <- live
      checkSettlement invoice amount
      Right (PaymentReceived amount)
    GiveCredit credit -> do
      invoice <- live
      checkReason credit.reason
      checkSettlement invoice credit.amount
      Right (Credited credit)
    VoidInvoice reason -> do
      invoice <- live
      checkReason reason
      notBeforeVersion invoice
      for_ invoice.pendingEdit $ \edit -> notBefore edit.on
      when (settled invoice /= mempty) $ Left AlreadySettledInPart
      Right (Voided reason)
 where
  taxFor issued terms = first RulesMissing (context.taxOn issued terms)

  accept issued terms = do
    checkTerms terms
    notTooEarly (workStarts terms)
    when (max terms.work.to (dueOn issued terms) > latest) $ Left (TooFarAhead latest)

  notBefore saved = when (on < saved) $ Left (BeforeItWasSaved saved)

  notBeforeVersion invoice =
    when (on < invoice.versionOn) $ Left (BeforeLatestVersion invoice.versionOn)

  latest = addGregorianYearsClip 10 context.today

  notTooEarly date =
    when (yearOf date < context.booksOpenedIn) $ Left (BeforeTheBooksOpened context.booksOpenedIn)

  live = case current of
    Nothing -> Left NoInvoiceYet
    Just (Draft _) -> Left NotIssued
    Just (Void _) -> Left InvoiceIsVoid
    Just (Live invoice)
      | on < invoice.issuedOn -> Left (BeforeIssueDate invoice.issuedOn)
      | otherwise -> Right invoice

  checkSettlement invoice amount = do
    when (amount <= mempty) $ Left AmountNotPositive
    when (amount > outstanding invoice) $ Left (MoreThanOutstanding (outstanding invoice))

-- | The most lines on one invoice.
mostLines :: Int
mostLines = 100

-- | The most that one invoice can come to, without tax.
mostPerInvoice :: Money
mostPerInvoice = Money 1000000000000

checkTerms :: Terms -> Either InvoiceError ()
checkTerms terms = do
  when (any ((<= mempty) . (.net)) terms.lines) $ Left AmountNotPositive
  when (terms.work.to < terms.work.from) $ Left WorkEndsBeforeItStarts
  when (terms.paymentDays < 0) $ Left PaymentDaysNegative
  when (netTotal terms > mostPerInvoice) $ Left (TotalTooHigh mostPerInvoice)
  when (length terms.lines > mostLines) $ Left (TooManyLines mostLines)
  when (blank terms.customer.name) $ Left CustomerMissing
  when (any (blank . (.description)) terms.lines) $ Left DescriptionMissing
  when (tooLong terms.customer.name || any (tooLong . (.description)) terms.lines) $
    Left (TextTooLong mostCharacters)

checkReason :: Text -> Either InvoiceError ()
checkReason reason = do
  when (blank reason) $ Left ReasonMissing
  when (tooLong reason) $ Left (TextTooLong mostCharacters)
