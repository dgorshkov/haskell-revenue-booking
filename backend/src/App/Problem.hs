-- | What the client is told when something is not possible.
module App.Problem
  ( Problem (..)
  , Reason (..)
  , problem
  , toServerError
  , jsonHeaders
  , fromInvoice
  , fromCompany
  , fromReport
  , fromHistory
  , fromSample
  , fromRules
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

fromInvoice :: InvoiceError -> Problem
fromInvoice = \case
  RulesMissing e -> fromRules e
  e -> problem Refused $ case e of
    NotADraft -> "This invoice has already been sent."
    NotIssued -> "This invoice is still a draft. Issue it first."
    InvoiceIsVoid -> "This invoice is void and cannot change any more."
    NoInvoiceYet -> "Save a draft first."
    NothingToReissue -> "There are no changes to send."
    NothingToDiscard -> "There is no change to discard."
    NothingChanged -> "Nothing has changed."
    AmountNotPositive -> "Amounts have to be more than zero."
    MoreThanOutstanding left -> "Only " <> amount left <> " is left to settle on this invoice."
    BelowWhatIsSettled settledSoFar ->
      "The new total is below the " <> amount settledSoFar <> " that is already paid or credited."
    AlreadySettledInPart -> "An invoice with payments or credits cannot be voided. Give a credit instead."
    InTheFuture on -> date on <> " is in the future."
    BeforeIssueDate issued -> "The invoice was issued on " <> date issued <> ". The date cannot be earlier."
    BeforeItWasSaved saved -> "This version was saved on " <> date saved <> ". The date cannot be earlier."
    BeforeLatestVersion issued -> "The latest version was issued on " <> date issued <> ". The date cannot be earlier."
    BeforeTheBooksOpened year -> "The company's books start in " <> number year <> ". Dates cannot be earlier."
    WorkEndsBeforeItStarts -> "The work cannot end before it starts."
    PaymentDaysNegative -> "The number of days to pay cannot be negative."
    TooFarAhead latest -> "Work and payment have to be over by " <> date latest <> "."
    TotalTooHigh most -> "An invoice can come to at most " <> amount most <> " without tax."
    CustomerMissing -> "The invoice needs a customer."
    DescriptionMissing -> "Each line needs a description."
    ReasonMissing -> "Give a reason."
    TextTooLong most -> tooLongFor most
    TooManyLines most -> "An invoice can have at most " <> number most <> " lines."

fromCompany :: CompanyError -> Problem
fromCompany = \case
  NameMissing -> problem Refused "The company needs a name."
  CompanyTextTooLong most -> problem Refused (tooLongFor most)
  NoRulesToStartWith e -> fromRules e

tooLongFor :: Int -> Text
tooLongFor most = "A text can have at most " <> number most <> " characters."

fromSample :: SampleError -> Problem
fromSample = \case
  YearNotOpen from to -> problem Refused ("Choose a year from " <> number from <> " to " <> number to <> ".")
  TooManyOrFew most -> problem Refused ("Choose between 1 and " <> number most <> " invoices.")
  SalesTooLow least -> problem Refused ("Sales have to be at least " <> amount least <> " for each invoice.")
  NotPossible e -> fromInvoice e

fromReport :: ReportError -> Problem
fromReport = \case
  RulesProblem e -> fromRules e
  BeforeTheFirstYear year -> problem Refused ("The company's books start in " <> number year <> ".")
  NotStartedYet year -> problem Refused (number year <> " had not started yet on that day.")
  BrokenHistory invoice e -> fromHistory invoice e

fromHistory :: InvoiceId -> ReplayError -> Problem
fromHistory (InvoiceId i) e =
  problem Broken ("The stored history of invoice " <> number i <> " cannot be read: " <> number e <> ".")

fromRules :: RuleError -> Problem
fromRules = \case
  NoRulesFor (Jurisdiction place) year -> problem Refused ("There are no rules for " <> place <> " in " <> number year <> ".")
  NoSalesTaxRule (Region place) (Category category) year ->
    problem Refused ("There is no sales tax rule for " <> category <> " in " <> place <> " in " <> number year <> ".")
  NoMethodChangeRule (Jurisdiction place) year ->
    problem Broken ("The rules for " <> place <> " in " <> number year <> " do not say what happens when a company changes its method.")

number :: (Show a) => a -> Text
number = Text.pack . show

date :: Day -> Text
date = number

-- | Written like 1,234.50.
amount :: Money -> Text
amount (Money c) = sign <> thousands (number whole) <> "." <> Text.justifyRight 2 '0' (number part)
 where
  (whole, part) = abs c `divMod` 100
  sign = if c < 0 then "-" else ""
  thousands = Text.reverse . Text.intercalate "," . Text.chunksOf 3 . Text.reverse
