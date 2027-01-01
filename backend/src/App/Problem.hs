-- | What the client is told when something is not possible.
module App.Problem
  ( Problem (..)
  , Reason (..)
  , problem
  , toServerError
  , jsonHeaders
  , invoiceProblem
  , companyProblem
  , reportProblem
  , historyProblem
  , sampleProblem
  , ruleProblem
  ) where

import Booking.Company
import Booking.Invoice
import Booking.Invoice.Decide
import Booking.Json
import Booking.Money
import Booking.Report
import Booking.Rules
import Booking.Samples (SampleError (..))
import Data.Aeson (ToJSON, encode)
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Time (Day)
import GHC.Generics (Generic)
import Network.HTTP.Types (Header)
import Servant (ServerError (..), err400, err404, err409, err422, err500)

data Problem = Problem
  { reason :: Reason
  , message :: Text
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain Problem

data Reason
  = -- | The request itself cannot be read.
    Unreadable
  | NotFound
  | -- | Not based on what is stored, for example because somebody else changed it first.
    Conflict
  | -- | Understood, but against the rules.
    Refused
  | -- | Something is wrong on our side.
    Broken
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain Reason

problem :: Reason -> Text -> Problem
problem = Problem

toServerError :: Problem -> ServerError
toServerError p =
  base {errBody = encode p, errHeaders = jsonHeaders}
 where
  base = case p.reason of
    Unreadable -> err400
    NotFound -> err404
    Conflict -> err409
    Refused -> err422
    Broken -> err500

jsonHeaders :: [Header]
jsonHeaders = [("Content-Type", "application/json;charset=utf-8")]

invoiceProblem :: InvoiceError -> Problem
invoiceProblem = \case
  RulesMissing e -> ruleProblem e
  e -> problem Refused $ case e of
    NotADraft -> "This invoice has already been issued."
    NotIssued -> "This invoice is still a draft. Issue it first."
    InvoiceIsVoid -> "This invoice is void and cannot change any more."
    NoInvoiceYet -> "Save a draft first."
    NothingToReissue -> "There is no pending edit to issue."
    NothingToDiscard -> "There is no pending edit to discard."
    NothingChanged -> "Nothing has changed."
    AmountNotPositive -> "Amounts have to be more than zero."
    MoreThanOutstanding left -> "Only " <> amount left <> " is left to settle on this invoice."
    BelowPaidOrCredited soFar ->
      "The new total is below the " <> amount soFar <> " that is already paid or credited."
    AlreadyPaidOrCredited -> "An invoice with payments or credit notes cannot be voided. Issue a credit note instead."
    InTheFuture on -> date on <> " is in the future."
    BeforeIssueDate issuedOn -> "The invoice was issued on " <> date issuedOn <> ". The date cannot be earlier."
    BeforeItWasSaved savedOn -> "This version was saved on " <> date savedOn <> ". The date cannot be earlier."
    BeforeLastIssue lastIssuedOn -> "The latest version was issued on " <> date lastIssuedOn <> ". The date cannot be earlier."
    BeforeTheBooksOpened year -> "The company's books start in " <> shown year <> ". Dates cannot be earlier."
    WorkEndsBeforeItStarts -> "The work cannot end before it starts."
    PaymentDaysNegative -> "The number of days to pay cannot be negative."
    TooFarAhead latest -> "Work and payment have to be over by " <> date latest <> "."
    TotalTooHigh limit -> "An invoice can come to at most " <> amount limit <> " without tax."
    CustomerMissing -> "The invoice needs a customer."
    DescriptionMissing -> "Each line item needs a description."
    ReasonMissing -> "Give a reason."
    TextTooLong limit -> tooLongFor limit
    TooManyLineItems limit -> "An invoice can have at most " <> shown limit <> " line items."

companyProblem :: CompanyError -> Problem
companyProblem = \case
  NameMissing -> problem Refused "The company needs a name."
  CompanyTextTooLong limit -> problem Refused (tooLongFor limit)
  NoRulesToStartWith e -> ruleProblem e

tooLongFor :: Int -> Text
tooLongFor limit = "A text can have at most " <> shown limit <> " characters."

sampleProblem :: SampleError -> Problem
sampleProblem = \case
  YearNotOpen from to -> problem Refused ("Choose a year from " <> shown from <> " to " <> shown to <> ".")
  TooManyOrFew limit -> problem Refused ("Choose between 1 and " <> shown limit <> " invoices.")
  NetTotalTooLow limit -> problem Refused ("The net total has to be at least " <> amount limit <> " for each invoice.")
  NotPossible e -> invoiceProblem e

reportProblem :: ReportError -> Problem
reportProblem = \case
  RulesProblem e -> ruleProblem e
  BeforeTheFirstYear year -> problem Refused ("The company's books start in " <> shown year <> ".")
  NotStartedYet year -> problem Refused (shown year <> " had not started yet on that day.")
  BrokenHistory invoice e -> historyProblem invoice e

historyProblem :: InvoiceId -> ReplayError -> Problem
historyProblem (InvoiceId invoiceId) e =
  problem Broken ("The stored history of invoice " <> shown invoiceId <> " cannot be read: " <> shown e <> ".")

ruleProblem :: RuleError -> Problem
ruleProblem = \case
  NoRulesFor (Jurisdiction place) year -> problem Refused ("There are no rules for " <> place <> " in " <> shown year <> ".")
  NoSalesTaxRule (Region place) (Category category) year ->
    problem Refused ("There is no sales tax rule for " <> category <> " in " <> place <> " in " <> shown year <> ".")
  NoMethodChangeRule (Jurisdiction place) year ->
    problem Broken ("The rules for " <> place <> " in " <> shown year <> " do not say what happens when a company changes its method.")

shown :: (Show a) => a -> Text
shown = Text.pack . show

date :: Day -> Text
date = shown

-- | Written like 1,234.50.
amount :: Money -> Text
amount (Money c) = sign <> thousands (shown whole) <> "." <> Text.justifyRight 2 '0' (shown part)
 where
  (whole, part) = abs c `divMod` 100
  sign = if c < 0 then "-" else ""
  thousands = Text.reverse . Text.intercalate "," . Text.chunksOf 3 . Text.reverse
