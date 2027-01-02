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
import Booking.Activity (DatedCreditNote (..), DatedPayment (..), activity)
import Booking.Calendar (yearOf)
import Booking.Company
import Booking.Invoice
import Booking.Invoice.Action (possibleActions)
import Booking.Invoice.Decide
import Booking.Invoice.Event (RecordedEvent (..))
import Booking.Invoice.Event qualified as Event
import Booking.MethodDecision (MethodSelection (..), prepaymentTreatmentFor)
import Booking.RecognitionByYear (recognitionByMethod)
import Booking.Report
import Booking.Rules
import Booking.SalesTax (salesTaxFor)
import Booking.SalesTaxByRule
import Booking.Samples
import Booking.Summary (summarize)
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
        companies <- onDatabase env allCompanies
        traverse (uncurry (companyDetail env)) companies
    , createCompany = \company -> do
        orProblem companyProblem (checkCompany env.ruleBook company)
        companyId <- onDatabase env (`addCompany` company)
        companyDetail env companyId company
    , invoices = \companyId -> do
        (_, histories) <- companyWithHistories env companyId
        today <- earliestToday <$> liftIO env.now
        for (Map.toList histories) $ \(invoiceId, history) -> do
          current <- currentState invoiceId history
          pure (InvoiceListItem invoiceId (summarize today current))
    , createInvoice = createInvoice env
    , addSampleYear = \companyId request -> do
        now <- liftIO env.now
        when (request.on > latestToday now) $ stop (invoiceProblem (InTheFuture request.on))
        inTransaction env $ \db -> addSample env db now request.on companyId request.plan
        pure (SampleYearResult request.plan.invoices)
    , report = \companyId year asOf asIfAlways -> do
        (company, histories) <- companyWithHistories env companyId
        orProblem reportProblem $ do
          known <- maybe Right (`asItStood` year) asOf histories
          yearlyReport env.ruleBook company (selection asIfAlways) known year
    , overview = \companyId asIfAlways -> do
        (company, histories) <- companyWithHistories env companyId
        let lastYear = maximum (company.startedIn : yearsCovered env.ruleBook company.jurisdiction)
        orProblem reportProblem (yearOverviews env.ruleBook company (selection asIfAlways) histories lastYear)
    , invoice = showInvoice env
    , saveContent = \invoiceId request -> changeInvoice env invoiceId request.version request.on $ \case
        Draft _ -> SaveDraft request.content
        _ -> Edit request.content
    , issue = \invoiceId request -> changeInvoice env invoiceId request.version request.on $ \case
        Draft _ -> Issue
        _ -> Reissue
    , discardEdit = \invoiceId request -> changeInvoice env invoiceId request.version request.on (const DiscardEdit)
    , recordPayment = \invoiceId request -> changeInvoice env invoiceId request.version request.on (const (RecordPayment request.amount))
    , issueCreditNote = \invoiceId request -> changeInvoice env invoiceId request.version request.on (const (IssueCreditNote CreditNote {amount = request.amount, reason = request.reason}))
    , voidInvoice = \invoiceId request -> changeInvoice env invoiceId request.version request.on (const (VoidInvoice request.reason))
    , salesTax = \companyId year -> do
        (company, histories) <- companyWithHistories env companyId
        ruleSet <- orProblem ruleProblem (rulesFor env.ruleBook company.jurisdiction year)
        current <- Map.traverseWithKey currentState histories
        pure (salesTaxByRule ruleSet (Map.toList (Map.mapMaybe issuedInvoice current)))
    , rules = \jurisdiction -> case [ruleSet | year <- yearsCovered env.ruleBook jurisdiction, Right ruleSet <- [rulesFor env.ruleBook jurisdiction year]] of
        [] -> stop (Problem NotFound "There are no rules for this place.")
        ruleSets -> pure ruleSets
    }
 where
  selection = maybe AsTheRulesSay AsIfAlways

-- | A company's currency is that of the rules it started under.
companyDetail :: Env -> CompanyId -> Company -> Handler CompanyDetail
companyDetail env companyId company = do
  ruleSet <- orProblem ruleProblem (rulesFor env.ruleBook company.jurisdiction company.startedIn)
  pure CompanyDetail {id = companyId, company, currency = ruleSet.currency}

-- | The same request again adds nothing, and gets the invoice from the first time.
createInvoice :: Env -> CompanyId -> CreateInvoiceRequest -> Handler InvoiceDetail
createInvoice env companyId request = do
  invoiceId <- inTransaction env $ \db -> do
    company <- lockedCompany db companyId
    lift (findInvoiceByRequest db companyId request.requestId) >>= maybe (add db company) (sameAsBefore db)
  showInvoice env invoiceId
 where
  add db company = do
    event <- decideEvent env db companyId company request.on (SaveDraft request.content) Nothing
    invoiceId <- lift (addInvoice db companyId request.requestId)
    lift (appendEvent db invoiceId 1 event)
    pure invoiceId

  sameAsBefore db invoiceId = do
    (_, history) <- orNotFound "invoice" (findHistory db invoiceId)
    when ([(recorded.on, recorded.event) | recorded <- take 1 history] /= [(request.on, Event.Drafted request.content)]) $
      stop (Problem Conflict "This invoice is already saved, but not with these changes. Open it from the list and change it there.")
    pure invoiceId

-- | Do something to an invoice. What exactly may depend on its current state.
changeInvoice :: Env -> InvoiceId -> Int -> Day -> (Invoice -> Command) -> Handler InvoiceDetail
changeInvoice env invoiceId version on toCommand = do
  inTransaction env $ \db -> do
    (companyId, _) <- orNotFound "invoice" (findHistory db invoiceId)
    company <- lockedCompany db companyId
    -- Read again now that nobody else can add to it.
    (_, history) <- orNotFound "invoice" (findHistory db invoiceId)
    when (length history /= version) $
      stop (Problem Conflict "Somebody else has changed this invoice. Look at it again and retry.")
    current <- currentState invoiceId history
    event <- decideEvent env db companyId company on (toCommand current) (Just current)
    lift (appendEvent db invoiceId (length history + 1) event)
  showInvoice env invoiceId

-- | Check a request and turn it into an event, using the invoice's company for the
-- first year, the next number and the rules.
decideEvent :: Env -> Connection -> CompanyId -> Company -> Day -> Command -> Maybe Invoice -> ExceptT Problem IO RecordedEvent
decideEvent env db companyId company on command current = do
  now <- lift env.now
  issuedInYear <- lift (countIssued db companyId (yearOf on))
  let context =
        DecisionContext
          { today = latestToday now
          , firstYear = company.startedIn
          , nextNumber = invoiceNumber (yearOf on) (issuedInYear + 1)
          , salesTaxOn = salesTaxFor env.ruleBook company.jurisdiction
          }
  event <- orProblem invoiceProblem (decide context on command current)
  pure RecordedEvent {on, recordedAt = now, event}

showInvoice :: Env -> InvoiceId -> Handler InvoiceDetail
showInvoice env invoiceId = do
  now <- liftIO env.now
  (companyId, history) <- orNotFound "invoice" (withDatabase env.pool (`findHistory` invoiceId))
  company <- orNotFound "company" (withDatabase env.pool (`findCompany` companyId))
  current <- currentState invoiceId history
  let (content, issued) = case current of
        Draft (Dated _ draft) -> (draft, Nothing)
        Issued invoice -> (invoice.content, Just invoice)
        Void invoice -> (invoice.content, Just invoice)
  recognition <- for (issuedInvoice current) $ \invoice -> do
    ruleSet <- orProblem ruleProblem (rulesFor env.ruleBook company.jurisdiction (yearOf invoice.issuedOn))
    pure (recognitionByMethod (prepaymentTreatmentFor company ruleSet) invoice)
  pure
    InvoiceDetail
      { id = invoiceId
      , companyId
      , version = length history
      , summary = summarize (earliestToday now) current
      , content
      , pendingEdit = (.value) <$> (issued >>= (.pendingEdit))
      , taxes = foldMap (.taxes) issued
      , payments = [DatedPayment {on, amount} | Dated on amount <- foldMap (.payments) issued]
      , creditNotes = [DatedCreditNote {on, amount = creditNote.amount, reason = creditNote.reason} | Dated on creditNote <- foldMap (.creditNotes) issued]
      , activity = activity history
      , actions = possibleActions current
      , recognition
      }

companyWithHistories :: Env -> CompanyId -> Handler (Company, Map InvoiceId [RecordedEvent])
companyWithHistories env companyId = do
  company <- orNotFound "company" (withDatabase env.pool (`findCompany` companyId))
  histories <- onDatabase env (`companyHistories` companyId)
  pure (company, histories)

currentState :: (Stops m) => InvoiceId -> [RecordedEvent] -> m Invoice
currentState invoiceId = orProblem (historyProblem invoiceId) . replay

-- | Requests that cannot be read are answered in the same form as other problems.
formatters :: ErrorFormatters
formatters =
  defaultErrorFormatters
    { bodyParserErrorFormatter = unreadable
    , urlParseErrorFormatter = unreadable
    , notFoundErrorFormatter = \_ -> toServerError (Problem NotFound "There is nothing at this address.")
    }
 where
  unreadable _ _ reason = toServerError (Problem Unreadable (Text.pack reason))
