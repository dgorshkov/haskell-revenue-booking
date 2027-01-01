{-# LANGUAGE DeriveAnyClass #-}
{-# LANGUAGE TypeOperators #-}

-- | The HTTP API: what can be asked, and how each request is answered.
module App.Api
  ( Api (..)
  , Env (..)
  , application
  , addDemo

    -- * What is sent and received
  , CompanyEntry (..)
  , NewInvoice (..)
  , DraftChange (..)
  , Issuing (..)
  , Discarding (..)
  , NewPayment (..)
  , NewSampleYear (..)
  , NewCredit (..)
  , Voiding (..)
  , Added (..)
  , InvoiceEntry (..)
  , InvoiceDetail (..)
  ) where

import App.Problem
import App.Refusals (explainRefusals, refuseLarge)
import App.StorableJson (StorableJson)
import App.Store
import Booking.Activity (Activity, CreditNote, Payment, creditsIn, paymentsIn)
import Booking.Activity qualified as Activity
import Booking.Books (Policy (..), timingFor)
import Booking.Calendar (yearOf)
import Booking.Company
import Booking.DemoCompanies
import Booking.Invoice
import Booking.Invoice.Action
import Booking.Invoice.Decide
import Booking.Invoice.Event
import Booking.Json
import Booking.Money (Money)
import Booking.Report
import Booking.Rules
import Booking.Samples
import Booking.SalesTax (salesTaxFor)
import Booking.Summary
import Booking.TaxUse
import Booking.Years (ByMethod, byMethod)
import Control.Exception (Exception, throwIO, try)
import Control.Monad (when)
import Control.Monad.IO.Class (MonadIO, liftIO)
import Control.Monad.Trans.Class (lift)
import Control.Monad.Trans.Except (ExceptT, runExceptT, throwE)
import Data.Aeson (FromJSON, ToJSON)
import Data.Foldable (for_)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Pool (Pool)
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Time (Day, UTCTime (utctDay), addUTCTime)
import Data.Time.Calendar (Year)
import Data.Traversable (for)
import Data.UUID.Types (UUID)
import Database.PostgreSQL.Simple (Connection, withTransaction)
import GHC.Generics (Generic)
import Servant hiding (Summary)
import Servant.Server.Generic (AsServer)

data Api mode = Api
  { companies :: mode :- "companies" :> Get '[JSON] [CompanyEntry]
  , createCompany :: mode :- "companies" :> ReqBody '[StorableJson] Company :> PostCreated '[JSON] CompanyEntry
  , invoices :: mode :- "companies" :> Capture "company" CompanyId :> "invoices" :> Get '[JSON] [InvoiceEntry]
  , createInvoice ::
      mode
        :- "companies"
          :> Capture "company" CompanyId
          :> "invoices"
          :> ReqBody '[StorableJson] NewInvoice
          :> PostCreated '[JSON] InvoiceDetail
  , addSampleYear ::
      mode
        :- "companies"
          :> Capture "company" CompanyId
          :> "sample-years"
          :> ReqBody '[StorableJson] NewSampleYear
          :> PostCreated '[JSON] Added
  , report ::
      mode
        :- "companies"
          :> Capture "company" CompanyId
          :> "reports"
          :> Capture "year" Year
          :> QueryParam "asOf" UTCTime
          :> QueryParam "asIfAlways" Basis
          :> Get '[JSON] Report
  , overview ::
      mode
        :- "companies"
          :> Capture "company" CompanyId
          :> "overview"
          :> QueryParam "asIfAlways" Basis
          :> Get '[JSON] [YearInShort]
  , invoice :: mode :- "invoices" :> Capture "invoice" InvoiceId :> Get '[JSON] InvoiceDetail
  , saveDraft :: mode :- ChangeInvoice "draft" DraftChange Put
  , issue :: mode :- ChangeInvoice "issue" Issuing Post
  , discard :: mode :- ChangeInvoice "discard" Discarding Post
  , pay :: mode :- ChangeInvoice "payments" NewPayment PostCreated
  , credit :: mode :- ChangeInvoice "credits" NewCredit PostCreated
  , void :: mode :- ChangeInvoice "void" Voiding Post
  , salesTax ::
      mode
        :- "companies"
          :> Capture "company" CompanyId
          :> "sales-tax"
          :> Capture "year" Year
          :> Get '[JSON] [RuleUse]
  , rules :: mode :- "rules" :> Capture "jurisdiction" Jurisdiction :> Get '[JSON] [RuleSet]
  }
  deriving stock (Generic)

-- | Every change to an invoice answers with the invoice as it is afterwards.
type ChangeInvoice path body verb =
  "invoices" :> Capture "invoice" InvoiceId :> path :> ReqBody '[StorableJson] body :> verb '[JSON] InvoiceDetail

data CompanyEntry = CompanyEntry
  { id :: CompanyId
  , company :: Company
  , currency :: Text
  -- ^ Of all its amounts.
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain CompanyEntry

-- | The client makes up the name of the request. When no answer arrives, it can send
-- the same request again without adding a second invoice.
data NewInvoice = NewInvoice {request :: UUID, on :: Day, terms :: Terms}
  deriving stock (Eq, Show, Generic)
  deriving (FromJSON) via Plain NewInvoice

-- Changes to an invoice. Each one names the version it is based on, and is refused
-- when somebody else has changed the invoice since.

-- | The next version to send: the draft itself, or a correction to an invoice that
-- the customer already has.
data DraftChange = DraftChange {version :: Int, on :: Day, terms :: Terms}
  deriving stock (Eq, Show, Generic)
  deriving (FromJSON) via Plain DraftChange

-- | Send the draft, for the first time or again.
data Issuing = Issuing {version :: Int, on :: Day}
  deriving stock (Eq, Show, Generic)
  deriving (FromJSON) via Plain Issuing

-- | Throw away a correction that was not sent. The customer keeps what they have.
data Discarding = Discarding {version :: Int, on :: Day}
  deriving stock (Eq, Show, Generic)
  deriving (FromJSON) via Plain Discarding

data NewPayment = NewPayment {version :: Int, on :: Day, amount :: Money}
  deriving stock (Eq, Show, Generic)
  deriving (FromJSON) via Plain NewPayment

data NewCredit = NewCredit {version :: Int, on :: Day, amount :: Money, reason :: Text}
  deriving stock (Eq, Show, Generic)
  deriving (FromJSON) via Plain NewCredit

data Voiding = Voiding {version :: Int, on :: Day, reason :: Text}
  deriving stock (Eq, Show, Generic)
  deriving (FromJSON) via Plain Voiding

data InvoiceEntry = InvoiceEntry {id :: InvoiceId, summary :: Summary}
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain InvoiceEntry

data InvoiceDetail = InvoiceDetail
  { id :: InvoiceId
  , company :: CompanyId
  , version :: Int
  , summary :: Summary
  , terms :: Terms
  -- ^ What the customer has, or the draft if nothing was sent yet.
  , draft :: Maybe Terms
  -- ^ A correction that has not been sent.
  , taxes :: [LineTaxes]
  -- ^ For each line, in the same order.
  , payments :: [Payment]
  , credits :: [CreditNote]
  , activity :: [Activity]
  , actions :: [Action]
  -- ^ What can be done with the invoice now.
  , counts :: Maybe ByMethod
  -- ^ In which years it counts. A draft or a void invoice counts in none.
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain InvoiceDetail

-- | The day it is for the person who asks, and what to invent up to that day.
data NewSampleYear = NewSampleYear {on :: Day, plan :: SampleYear}
  deriving stock (Eq, Show, Generic)
  deriving (FromJSON) via Plain NewSampleYear

-- | How many invoices were added.
newtype Added = Added {added :: Int}
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain Added

data Env = Env
  { pool :: Pool Connection
  , book :: RuleBook
  , now :: IO UTCTime
  }

application :: Env -> Application
application env = refuseLarge . explainRefusals $ serveWithContext (Proxy @("api" :> NamedRoutes Api)) (formatters :. EmptyContext) (server env)

-- | It is not the same day everywhere on earth. An invoice is overdue only when the
-- day it was due is over everywhere, and a date is in the future only when that day
-- has not begun anywhere.
earliestToday, latestToday :: UTCTime -> Day
earliestToday = utctDay . addUTCTime (-12 * 60 * 60)
latestToday = utctDay . addUTCTime (14 * 60 * 60)

-- | Fill an empty database with the demo companies. Nobody asks for them, so nobody's
-- day is known, and they stop at the day it still is somewhere.
addDemo :: Env -> IO ()
addDemo env = do
  now <- env.now
  let today = earliestToday now
  result <- withDatabase env.pool $ \db -> withTransaction db . runExceptT $ do
    existing <- lift (allCompanies db)
    when (null existing) $
      for_ (demoCompanies (yearOf today)) $ \(company, years) -> do
        key <- lift (addCompany db company)
        for_ years (addSample env db now today key)
  either (fail . Text.unpack . (.message)) pure result

addSample :: Env -> Connection -> UTCTime -> Day -> CompanyId -> SampleYear -> ExceptT Problem IO ()
addSample env db now today key plan = do
  company <- lift (lockCompany db key) *> found "company" (findCompany db key)
  used <- lift (issuedIn db key plan.year)
  histories <- orProblem fromSample (sampleYear env.book company now today used plan)
  lift (addHistories db key histories)

server :: Env -> Api AsServer
server env =
  Api
    { companies = do
        everyone <- onDatabase env allCompanies
        traverse (uncurry (companyEntry env)) everyone
    , createCompany = \company -> do
        orProblem fromCompany (checkCompany env.book company)
        key <- onDatabase env (`addCompany` company)
        companyEntry env key company
    , invoices = \key -> do
        (_, histories) <- companyWithHistories env key
        today <- earliestToday <$> liftIO env.now
        for (Map.toList histories) $ \(invoice, history) -> do
          current <- currentState invoice history
          pure (InvoiceEntry invoice (summarise today current))
    , createInvoice = \key new -> do
        invoice <- inTransaction env $ \db -> do
          company <- lift (lockCompany db key) *> found "company" (findCompany db key)
          lift (findRequested db key new.request) >>= \case
            Just invoice -> do
              (_, history) <- found "invoice" (findHistory db invoice)
              when ([(e.on, e.event) | e <- take 1 history] /= [(new.on, Drafted new.terms)]) $
                stop (problem Conflict "This invoice is already saved, but not with these changes. Open it from the list and change it there.")
              pure invoice
            Nothing -> do
              event <- decideOn env db key company new.on (SaveDraft new.terms) Nothing
              invoice <- lift (addInvoice db key new.request)
              lift (append db invoice 1 event)
              pure invoice
        showInvoice env invoice
    , addSampleYear = \key new -> do
        now <- liftIO env.now
        when (new.on > latestToday now) $ stop (fromInvoice (InTheFuture new.on))
        inTransaction env $ \db -> addSample env db now new.on key new.plan
        pure (Added new.plan.invoices)
    , report = \key year asOf asIfAlways -> do
        (company, histories) <- companyWithHistories env key
        orProblem fromReport $ do
          known <- maybe Right (`asItStood` year) asOf histories
          yearlyReport env.book company (policy asIfAlways) known year
    , overview = \key asIfAlways -> do
        (company, histories) <- companyWithHistories env key
        let lastYear = maximum (company.startedIn : yearsCovered env.book company.jurisdiction)
        orProblem fromReport (yearsInShort env.book company (policy asIfAlways) histories lastYear)
    , invoice = showInvoice env
    , saveDraft = \key r -> change env key r.version r.on $ \case
        Draft _ -> SaveDraft r.terms
        _ -> Edit r.terms
    , issue = \key r -> change env key r.version r.on $ \case
        Draft _ -> Issue
        _ -> Reissue
    , discard = \key r -> change env key r.version r.on (const DiscardEdit)
    , pay = \key r -> change env key r.version r.on (const (RecordPayment r.amount))
    , credit = \key r -> change env key r.version r.on (const (GiveCredit Credit {amount = r.amount, reason = r.reason}))
    , void = \key r -> change env key r.version r.on (const (VoidInvoice r.reason))
    , salesTax = \key year -> do
        (company, histories) <- companyWithHistories env key
        set <- orProblem fromRules (rulesFor env.book company.jurisdiction year)
        current <- Map.traverseWithKey currentState histories
        pure (usesOfSalesTax set [(invoice, i) | (invoice, Live i) <- Map.toList current])
    , rules = \place -> case [set | year <- yearsCovered env.book place, Right set <- [rulesFor env.book place year]] of
        [] -> stop (problem NotFound "There are no rules for this place.")
        sets -> pure sets
    }
 where
  policy = maybe AsTheRulesSay AsIfAlways

-- | A company's currency is that of the rules it started under.
companyEntry :: Env -> CompanyId -> Company -> Handler CompanyEntry
companyEntry env key company = do
  set <- orProblem fromRules (rulesFor env.book company.jurisdiction company.startedIn)
  pure CompanyEntry {id = key, company, currency = set.currency}

-- | Do something to an invoice. What exactly may depend on its current state.
change :: Env -> InvoiceId -> Int -> Day -> (Invoice -> Command) -> Handler InvoiceDetail
change env invoice version on toCommand = do
  inTransaction env $ \db -> do
    (key, _) <- found "invoice" (findHistory db invoice)
    company <- lift (lockCompany db key) *> found "company" (findCompany db key)
    -- Read again now that nobody else can add to it.
    (_, history) <- found "invoice" (findHistory db invoice)
    when (length history /= version) $
      stop (problem Conflict "Somebody else has changed this invoice. Look at it again and retry.")
    current <- currentState invoice history
    event <- decideOn env db key company on (toCommand current) (Just current)
    lift (append db invoice (length history + 1) event)
  showInvoice env invoice

-- | Check a request and turn it into an event, using the invoice's company for the
-- first year, the next number and the rules.
decideOn :: Env -> Connection -> CompanyId -> Company -> Day -> Command -> Maybe Invoice -> ExceptT Problem IO Recorded
decideOn env db key company on request current = do
  now <- lift env.now
  issued <- lift (issuedIn db key (yearOf on))
  let context =
        Context
          { today = latestToday now
          , booksOpenedIn = company.startedIn
          , nextNumber = invoiceNumber (yearOf on) (issued + 1)
          , taxOn = salesTaxFor env.book company.jurisdiction
          }
  event <- orProblem fromInvoice (decide context on request current)
  pure Recorded {on, recordedAt = now, event}

showInvoice :: Env -> InvoiceId -> Handler InvoiceDetail
showInvoice env key = do
  now <- liftIO env.now
  (owner, history) <- found "invoice" (withDatabase env.pool (`findHistory` key))
  company <- found "company" (withDatabase env.pool (`findCompany` owner))
  current <- currentState key history
  counts <- case current of
    Live i -> do
      set <- orProblem fromRules (rulesFor env.book company.jurisdiction (yearOf i.issuedOn))
      pure (Just (byMethod (timingFor company set) i))
    _ -> pure Nothing
  let detail terms draft taxes =
        InvoiceDetail
          { id = key
          , company = owner
          , version = length history
          , summary = summarise (earliestToday now) current
          , terms
          , draft
          , taxes
          , payments = paymentsIn history
          , credits = creditsIn history
          , activity = Activity.activity history
          , actions = possibleActions current
          , counts
          }
      issued i = detail i.terms ((.value) <$> i.pendingEdit) i.taxes
  pure $ case current of
    Draft (Dated _ terms) -> detail terms Nothing []
    Live i -> issued i
    Void i -> issued i

companyWithHistories :: Env -> CompanyId -> Handler (Company, Map InvoiceId [Recorded])
companyWithHistories env key = do
  company <- found "company" (withDatabase env.pool (`findCompany` key))
  histories <- onDatabase env (`companyHistories` key)
  pure (company, histories)

-- Problems can stop a request inside a transaction as well as outside one.

class (MonadIO m) => Stops m where
  stop :: Problem -> m a

instance Stops Handler where
  stop = throwError . toServerError

instance Stops (ExceptT Problem IO) where
  stop = throwE

orProblem :: (Stops m) => (e -> Problem) -> Either e a -> m a
orProblem explain = either (stop . explain) pure

found :: (Stops m) => Text -> IO (Maybe a) -> m a
found what look = liftIO look >>= maybe (stop (problem NotFound ("There is no such " <> what <> "."))) pure

currentState :: (Stops m) => InvoiceId -> [Recorded] -> m Invoice
currentState key = orProblem (fromReport . BrokenHistory key) . replay

onDatabase :: Env -> (Connection -> IO a) -> Handler a
onDatabase env = liftIO . withDatabase env.pool

-- | Nothing is written when the action stops with a problem.
inTransaction :: Env -> (Connection -> ExceptT Problem IO a) -> Handler a
inTransaction env action = do
  result <- liftIO . withDatabase env.pool $ \db ->
    try (withTransaction db (runExceptT (action db) >>= either (throwIO . Stopped) pure))
  either (\(Stopped p) -> stop p) pure result

newtype Stopped = Stopped Problem
  deriving stock (Show)
  deriving anyclass (Exception)

-- | Requests that cannot be read are answered in the same form as other problems.
formatters :: ErrorFormatters
formatters =
  defaultErrorFormatters
    { bodyParserErrorFormatter = unreadable
    , urlParseErrorFormatter = unreadable
    , notFoundErrorFormatter = \_ -> toServerError (problem NotFound "There is nothing at this address.")
    }
 where
  unreadable _ _ reason = toServerError (problem Unreadable (Text.pack reason))
