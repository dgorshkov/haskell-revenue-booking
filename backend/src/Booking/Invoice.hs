-- | An invoice is the list of things that happened to it.
--
-- 'decide' checks a request against the current state and turns it into an event.
-- 'replay' turns the events back into the current state. Nothing else changes an
-- invoice, so the history is always complete.
module Booking.Invoice
  ( -- * What an invoice says
    Terms (..)
  , Customer (..)
  , Line (..)
  , Work (..)
  , workStarts
  , netTotal

    -- * Events
  , Event (..)
  , IssuedAs (..)
  , ReissuedAs (..)
  , Credit (..)
  , LineTax (..)
  , LineTaxes (..)
  , totalTax
  , Recorded (..)
  , InvoiceNumber (..)
  , invoiceNumber

    -- * Current state
  , Invoice (..)
  , LiveInvoice (..)
  , Dated (..)
  , replay
  , ReplayError (..)
  , net
  , tax
  , gross
  , settled
  , outstanding
  , dueOn

    -- * Requests
  , Command (..)
  , Context (..)
  , InvoiceError (..)
  , mostPerInvoice
  , mostLines
  , decide
  , Action (..)
  , possibleActions
  ) where

import Booking.Json
import Booking.Money
import Booking.Rules
import Booking.Texts
import Control.Monad (foldM, when)
import Data.Aeson (FromJSON (..), ToJSON, Value (..))
import Data.Aeson.KeyMap qualified as KeyMap
import Data.Bifunctor (first)
import Data.Foldable (for_)
import Data.List.NonEmpty (NonEmpty)
import Data.Maybe (isJust)
import Data.Scientific (Scientific)
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Time (Day, UTCTime, addDays, addGregorianYearsClip)
import Data.Time.Calendar (Year)
import GHC.Generics (Generic)

data Terms = Terms
  { customer :: Customer
  , work :: Work
  , lines :: NonEmpty Line
  , paymentDays :: Int
  -- ^ Payment is due this many days after the invoice is issued.
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Plain Terms

data Customer = Customer
  { name :: Text
  , region :: Region
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Plain Customer

data Line = Line
  { description :: Text
  , category :: Category
  , net :: Money
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Plain Line

-- | When the work is done: on one day, or evenly over a period, both ends included.
data Work = Work {from :: Day, to :: Day}
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Plain Work

workStarts :: Terms -> Day
workStarts terms = terms.work.from

netTotal :: Terms -> Money
netTotal terms = foldMap (.net) terms.lines

newtype InvoiceNumber = InvoiceNumber Text
  deriving stock (Show)
  deriving newtype (Eq, Ord, ToJSON, FromJSON)

-- | Numbered from 1 within each year, like 2025-0001.
invoiceNumber :: Year -> Int -> InvoiceNumber
invoiceNumber year count = InvoiceNumber (shown year <> "-" <> Text.justifyRight 4 '0' (shown count))
 where
  shown :: (Show a) => a -> Text
  shown = Text.pack . show

data Event
  = Drafted Terms
  | Saved Terms
  | Issued IssuedAs
  | Edited Terms
  | -- | The change that was waiting will not be sent.
    EditDiscarded
  | Reissued ReissuedAs
  | PaymentReceived Money
  | Credited Credit
  | Voided Text
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Tagged Event

data IssuedAs = IssuedAs
  { number :: InvoiceNumber
  , terms :: Terms
  , taxes :: [LineTaxes]
  -- ^ For each line, in the same order.
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Plain IssuedAs

data ReissuedAs = ReissuedAs
  { terms :: Terms
  , taxes :: [LineTaxes]
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Plain ReissuedAs

-- | A price reduction, including the tax that goes with it.
data Credit = Credit
  { amount :: Money
  , reason :: Text
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Plain Credit

-- | The sales taxes on one line, fixed when the invoice was issued.
newtype LineTaxes = LineTaxes [LineTax]
  deriving stock (Eq, Show)
  deriving newtype (ToJSON)

-- | Events are never rewritten, so the form in which the first version stored
-- them has to stay readable: one tax for each line, without a name.
instance FromJSON LineTaxes where
  parseJSON = \case
    Object one -> LineTaxes . pure <$> parseJSON (Object (KeyMap.insertWith (\_ named -> named) "name" "Sales tax" one))
    taxes -> LineTaxes <$> parseJSON taxes

totalTax :: [LineTaxes] -> Money
totalTax perLine = foldMap (.amount) (concat [taxes | LineTaxes taxes <- perLine])

data LineTax = LineTax
  { name :: Text
  , basisPoints :: Scientific
  , amount :: Money
  , decidedOn :: Day
  , citation :: Citation
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Plain LineTax

-- | An event with the day it applies to and the moment we learned of it.
-- The two differ when something is entered late, and reports need both.
data Recorded = Recorded
  { on :: Day
  , recordedAt :: UTCTime
  , event :: Event
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Plain Recorded

data Invoice
  = -- | With the day it was last saved.
    Draft (Dated Terms)
  | Live LiveInvoice
  | Void LiveInvoice
  deriving stock (Eq, Show)

-- | An invoice the customer has. 'terms' are those of the latest issued version.
data LiveInvoice = LiveInvoice
  { number :: InvoiceNumber
  , issuedOn :: Day
  , revision :: Int
  , versionOn :: Day
  -- ^ The day the latest version was issued.
  , terms :: Terms
  , taxes :: [LineTaxes]
  , pendingEdit :: Maybe (Dated Terms)
  , payments :: [Dated Money]
  , credits :: [Dated Money]
  }
  deriving stock (Eq, Show)

data Dated a = Dated {on :: Day, value :: a}
  deriving stock (Eq, Show)

net, tax, gross, settled, outstanding :: LiveInvoice -> Money
net invoice = netTotal invoice.terms
tax invoice = totalTax invoice.taxes
gross invoice = net invoice <> tax invoice
settled invoice = foldMap (.value) (invoice.payments <> invoice.credits)
outstanding invoice = gross invoice `minus` settled invoice

dueOn :: Day -> Terms -> Day
dueOn issued terms = addDays (fromIntegral terms.paymentDays) issued

-- | The stored events do not form a possible history.
data ReplayError = ImpossibleEvent Int | NoEvents
  deriving stock (Eq, Show)

-- | Work out the current state from the events, oldest first.
replay :: [Recorded] -> Either ReplayError Invoice
replay = \case
  [] -> Left NoEvents
  created : rest -> do
    start <- maybe (Left (ImpossibleEvent 0)) Right (begin created)
    foldM step start (zip [1 ..] rest)
 where
  begin r = case r.event of
    Drafted terms -> Just (Draft (Dated r.on terms))
    _ -> Nothing
  step invoice (position, r) = maybe (Left (ImpossibleEvent position)) Right (apply invoice r)

apply :: Invoice -> Recorded -> Maybe Invoice
apply invoice r = case (invoice, r.event) of
  (Draft _, Saved terms) -> Just (Draft (Dated r.on terms))
  (Draft _, Issued as) ->
    Just . Live $
      LiveInvoice
        { number = as.number
        , issuedOn = r.on
        , revision = 1
        , versionOn = r.on
        , terms = as.terms
        , taxes = as.taxes
        , pendingEdit = Nothing
        , payments = []
        , credits = []
        }
  (Live i, Edited terms) -> Just (Live i {pendingEdit = Just (Dated r.on terms)})
  (Live i, EditDiscarded) -> Just (Live i {pendingEdit = Nothing})
  (Live i, Reissued as) ->
    Just (Live i {terms = as.terms, taxes = as.taxes, pendingEdit = Nothing, revision = i.revision + 1, versionOn = r.on})
  (Live i, PaymentReceived amount) -> Just (Live i {payments = i.payments <> [Dated r.on amount]})
  (Live i, Credited credit) -> Just (Live i {credits = i.credits <> [Dated r.on credit.amount]})
  (Live i, Voided _) -> Just (Void i {pendingEdit = Nothing})
  _ -> Nothing

data Command
  = SaveDraft Terms
  | Issue
  | Edit Terms
  | DiscardEdit
  | Reissue
  | RecordPayment Money
  | GiveCredit Credit
  | VoidInvoice Text
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON, FromJSON) via Tagged Command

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
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Tagged InvoiceError

-- | Something a person can do with an invoice.
data Action = ChangeTerms | SendInvoice | DropChange | TakePayment | CreditCustomer | CancelInvoice
  deriving stock (Eq, Show, Enum, Bounded, Generic)
  deriving (ToJSON) via Plain Action

-- | What makes sense now. The details of a request can still be refused.
possibleActions :: Invoice -> [Action]
possibleActions = \case
  Draft _ -> [ChangeTerms, SendInvoice]
  Live invoice ->
    [ChangeTerms]
      <> (if isJust invoice.pendingEdit then [SendInvoice, DropChange] else [])
      <> (if outstanding invoice > mempty then [TakePayment, CreditCustomer] else [])
      <> [CancelInvoice | settled invoice == mempty]
  Void _ -> []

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
