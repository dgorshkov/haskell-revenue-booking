-- | How each request of the 'Api' is answered.
module App.Server (application) where

import App.Api
import App.Demo (addSample)
import App.Env
import App.Problem
import App.Refusals (explainRefusals, refuseLarge)
import App.Store
import App.Today
import App.Transaction
import Booking.Activity (creditsIn, paymentsIn)
import Booking.Activity qualified as Activity
import Booking.Books (Policy (..), timingFor)
import Booking.Calendar (yearOf)
import Booking.Company
import Booking.Invoice
import Booking.Invoice.Action
import Booking.Invoice.Decide
import Booking.Invoice.Event
import Booking.Report
import Booking.Rules
import Booking.Samples
import Booking.SalesTax (salesTaxFor)
import Booking.Summary
import Booking.TaxUse
import Booking.Years (byMethod)
import Control.Monad (when)
import Control.Monad.IO.Class (liftIO)
import Control.Monad.Trans.Class (lift)
import Control.Monad.Trans.Except (ExceptT)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Text qualified as Text
import Data.Time (Day)
import Data.Traversable (for)
import Database.PostgreSQL.Simple (Connection)
import Servant hiding (Summary)
import Servant.Server.Generic (AsServer)

application :: Env -> Application
application env = refuseLarge . explainRefusals $ serveWithContext (Proxy @("api" :> NamedRoutes Api)) (formatters :. EmptyContext) (server env)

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
          company <- lockedCompany db key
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
    company <- lockedCompany db key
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

currentState :: (Stops m) => InvoiceId -> [Recorded] -> m Invoice
currentState key = orProblem (fromHistory key) . replay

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
