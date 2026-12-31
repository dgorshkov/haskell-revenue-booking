{-# LANGUAGE DeriveAnyClass #-}
{-# LANGUAGE TypeOperators #-}

-- | The HTTP API: what can be asked, and how each request is answered.
module App.Api
  ( Api (..)
  , Env (..)
  , application

    -- * What is sent and received
  , CompanyEntry (..)
  , NewInvoice (..)
  , InvoiceRequest (..)
  , InvoiceEntry (..)
  , InvoiceDetail (..)
  ) where

import App.Problem
import App.Store
import Booking.Books (Policy (..))
import Booking.Company
import Booking.Invoice
import Booking.Json
import Booking.Report
import Booking.Rules
import Booking.SalesTax (salesTaxFor)
import Booking.Summary
import Control.Exception (Exception, throwIO, try)
import Control.Monad (when)
import Control.Monad.IO.Class (MonadIO, liftIO)
import Control.Monad.Trans.Class (lift)
import Control.Monad.Trans.Except (ExceptT, runExceptT, throwE)
import Data.Aeson (FromJSON, ToJSON)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Pool (Pool, withResource)
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Time (Day, UTCTime (utctDay))
import Data.Time.Calendar (Year)
import Data.Traversable (for)
import Database.PostgreSQL.Simple (Connection, withTransaction)
import GHC.Generics (Generic)
import Servant hiding (Summary)
import Servant.Server.Generic (AsServer)

data Api mode = Api
  { companies :: mode :- "companies" :> Get '[JSON] [CompanyEntry]
  , createCompany :: mode :- "companies" :> ReqBody '[JSON] Company :> PostCreated '[JSON] CompanyEntry
  , invoices :: mode :- "companies" :> Capture "company" CompanyId :> "invoices" :> Get '[JSON] [InvoiceEntry]
  , createInvoice ::
      mode
        :- "companies"
          :> Capture "company" CompanyId
          :> "invoices"
          :> ReqBody '[JSON] NewInvoice
          :> PostCreated '[JSON] InvoiceDetail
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
  , command ::
      mode
        :- "invoices"
          :> Capture "invoice" InvoiceId
          :> "commands"
          :> ReqBody '[JSON] InvoiceRequest
          :> Post '[JSON] InvoiceDetail
  , rules :: mode :- "rules" :> Capture "jurisdiction" Jurisdiction :> Get '[JSON] [RuleSet]
  }
  deriving stock (Generic)

data CompanyEntry = CompanyEntry {id :: CompanyId, company :: Company}
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain CompanyEntry

data NewInvoice = NewInvoice {on :: Day, terms :: Terms}
  deriving stock (Eq, Show, Generic)
  deriving (FromJSON) via Plain NewInvoice

-- | Something to do to an invoice. The client says how many events it has seen, so
-- a request based on an old state is refused.
data InvoiceRequest = InvoiceRequest
  { on :: Day
  , eventsSeen :: Int
  , command :: Command
  }
  deriving stock (Eq, Show, Generic)
  deriving (FromJSON) via Plain InvoiceRequest

data InvoiceEntry = InvoiceEntry {id :: InvoiceId, summary :: Summary}
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain InvoiceEntry

data InvoiceDetail = InvoiceDetail
  { id :: InvoiceId
  , company :: CompanyId
  , summary :: Summary
  , terms :: Terms
  , pendingEdit :: Maybe Terms
  , taxes :: [LineTax]
  , history :: [Recorded]
  }
  deriving stock (Eq, Show, Generic)
  deriving (ToJSON) via Plain InvoiceDetail

data Env = Env
  { pool :: Pool Connection
  , book :: RuleBook
  , now :: IO UTCTime
  }

application :: Env -> Application
application env = serveWithContext (Proxy @("api" :> NamedRoutes Api)) (formatters :. EmptyContext) (server env)

server :: Env -> Api AsServer
server env =
  Api
    { companies = do
        everyone <- onDatabase env allCompanies
        pure [CompanyEntry key company | (key, company) <- everyone]
    , createCompany = \company -> do
        orProblem fromCompany (checkCompany env.book company)
        key <- onDatabase env (`addCompany` company)
        pure (CompanyEntry key company)
    , invoices = \key -> do
        (_, histories) <- companyWithHistories env key
        today <- utctDay <$> liftIO env.now
        for (Map.toList histories) $ \(invoice, history) -> do
          current <- currentState invoice history
          pure (InvoiceEntry invoice (summarise today current))
    , createInvoice = \key new -> do
        invoice <- inTransaction env $ \db -> do
          company <- lift (lockCompany db key) *> found "company" (findCompany db key)
          event <- decideOn env db key company new.on (SaveDraft new.terms) Nothing
          invoice <- lift (addInvoice db key)
          lift (append db invoice 1 event)
          pure invoice
        showInvoice env invoice
    , report = \key year asOf asIfAlways -> do
        (company, histories) <- companyWithHistories env key
        orProblem fromReport $
          yearlyReport env.book company (policy asIfAlways) (maybe Prelude.id asItStood asOf histories) year
    , overview = \key asIfAlways -> do
        (company, histories) <- companyWithHistories env key
        let lastYear = maximum (company.startedIn : yearsCovered env.book company.jurisdiction)
        orProblem fromReport (yearsInShort env.book company (policy asIfAlways) histories lastYear)
    , invoice = showInvoice env
    , command = \invoice request -> do
        inTransaction env $ \db -> do
          (key, _) <- found "invoice" (findHistory db invoice)
          company <- lift (lockCompany db key) *> found "company" (findCompany db key)
          -- Read again now that nobody else can add to it.
          (_, history) <- found "invoice" (findHistory db invoice)
          when (length history /= request.eventsSeen) $
            stop (problem Conflict "Somebody else has changed this invoice. Look at it again and retry.")
          current <- currentState invoice history
          event <- decideOn env db key company request.on request.command (Just current)
          lift (append db invoice (length history + 1) event)
        showInvoice env invoice
    , rules = \place -> case [set | year <- yearsCovered env.book place, Right set <- [rulesFor env.book place year]] of
        [] -> stop (problem NotFound "There are no rules for this place.")
        sets -> pure sets
    }
 where
  policy = maybe AsTheRulesSay AsIfAlways

-- | Check a request and turn it into an event, using the invoice's company for the
-- first year, the next number and the rules.
decideOn :: Env -> Connection -> CompanyId -> Company -> Day -> Command -> Maybe Invoice -> ExceptT Problem IO Recorded
decideOn env db key company on request current = do
  now <- lift env.now
  issued <- lift (issuedIn db key (yearOf on))
  let context =
        Context
          { today = utctDay now
          , booksOpenedIn = company.startedIn
          , nextNumber = invoiceNumber (yearOf on) (issued + 1)
          , taxOn = salesTaxFor env.book company.jurisdiction
          }
  event <- orProblem fromInvoice (decide context on request current)
  pure Recorded {on, recordedAt = now, event}

showInvoice :: Env -> InvoiceId -> Handler InvoiceDetail
showInvoice env key = do
  now <- liftIO env.now
  (company, history) <- found "invoice" (withResource env.pool (`findHistory` key))
  current <- currentState key history
  let detail terms pendingEdit taxes =
        InvoiceDetail {id = key, company, summary = summarise (utctDay now) current, terms, pendingEdit, taxes, history}
      issued i = detail i.terms i.pendingEdit i.taxes
  pure $ case current of
    Draft terms -> detail terms Nothing []
    Live i -> issued i
    Void i -> issued i

companyWithHistories :: Env -> CompanyId -> Handler (Company, Map InvoiceId [Recorded])
companyWithHistories env key = do
  company <- found "company" (withResource env.pool (`findCompany` key))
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
onDatabase env = liftIO . withResource env.pool

-- | Nothing is written when the action stops with a problem.
inTransaction :: Env -> (Connection -> ExceptT Problem IO a) -> Handler a
inTransaction env action = do
  result <- liftIO . withResource env.pool $ \db ->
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
