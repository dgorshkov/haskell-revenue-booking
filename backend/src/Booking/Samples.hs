-- | Invents a believable year of invoices.
--
-- A plan is turned into dated requests, and every request goes through
-- 'Booking.Invoice.Decide.decide' like a real one. So a sample cannot contain anything
-- that could not have happened.
module Booking.Samples
  ( SampleYear (..)
  , Business (..)
  , SampleError (..)
  , generateSampleYear
  ) where

import Booking.Calendar
import Booking.Company
import Booking.Invoice
import Booking.Invoice.Decide
import Booking.Invoice.Event (RecordedEvent (..))
import Booking.Json
import Booking.Money
import Booking.Rules
import Booking.SalesTax (salesTaxFor)
import Control.Monad (join, replicateM, when, zipWithM)
import Control.Monad.Trans.State.Strict (State, evalState, state)
import Data.Aeson (FromJSON)
import Data.Bifunctor (first)
import Data.List (nub, sort)
import Data.List.NonEmpty (NonEmpty (..))
import Data.List.NonEmpty qualified as NonEmpty
import Data.Ratio ((%))
import Data.Text (Text)
import Data.Time (Day, UTCTime (..), addDays, addGregorianMonthsClip, diffDays)
import Data.Time.Calendar (Year)
import Data.Traversable (for)
import GHC.Generics (Generic)
import System.Random (StdGen, mkStdGen, uniformR)

data SampleYear = SampleYear
  { year :: Year
  , business :: Business
  , sales :: Money
  -- ^ Roughly what the invoices should add up to, without tax.
  , invoices :: Int
  , seed :: Int
  -- ^ The same seed gives the same invoices.
  }
  deriving stock (Eq, Show, Generic)
  deriving (FromJSON) via Plain SampleYear

data Business = Projects | Subscriptions | LongSubscriptions | ProjectsAndSubscriptions
  deriving stock (Eq, Show, Generic)
  deriving (FromJSON) via Plain Business

data SampleError
  = YearNotOpen Year Year
  | TooManyOrFew Int
  | -- | The least for each invoice, on average.
    SalesTooLow Money
  | NotPossible InvoiceError
  deriving stock (Eq, Show)

-- | The most invoices in one sample.
maxInvoices :: Int
maxInvoices = 500

-- | The least sales for each invoice, on average. The smallest invoice gets at least a
-- fifth of the average (see the weights in 'generateInvoices'), which is then still 1.00.
minSalesPerInvoice :: Money
minSalesPerInvoice = Money 500

-- | The histories of a year's invoices, in order of invoice number. Nothing in them
-- is dated after today, or recorded later than now. The numbers continue after those already used that year.
generateSampleYear :: RuleBook -> Company -> UTCTime -> Day -> Int -> SampleYear -> Either SampleError [[RecordedEvent]]
generateSampleYear ruleBook company now today lastNumberUsed plan = do
  when (plan.year < company.startedIn || plan.year > lastYear) $ Left (YearNotOpen company.startedIn lastYear)
  when (plan.invoices < 1 || plan.invoices > maxInvoices) $ Left (TooManyOrFew maxInvoices)
  when (plan.sales < foldMap (const minSalesPerInvoice) [1 .. plan.invoices]) $ Left (SalesTooLow minSalesPerInvoice)
  zipWithM runSteps [lastNumberUsed + 1 ..] (evalState (generateInvoices setting plan) (mkStdGen plan.seed))
 where
  covered = yearsCovered ruleBook company.jurisdiction
  lastYear = minimum (yearOf today : [maximum covered | not (null covered)])
  setting =
    Setting
      { regions = nub [r.region | Right rules <- [rulesFor ruleBook company.jurisdiction plan.year], r <- rules.salesTax]
      , opened = yearStart company.startedIn
      , lastIssue = min today (yearEnd plan.year)
      , lastDayWithRules = yearEnd (maximum covered)
      }

  runSteps position steps = first NotPossible $ do
    let context =
          DecisionContext
            { today
            , firstYear = company.startedIn
            , nextNumber = invoiceNumber plan.year position
            , salesTaxOn = salesTaxFor ruleBook company.jurisdiction
            }
        -- The current state is worked out from the events so far, as the API does.
        go history [] = Right history
        go history (step : rest)
          | step.on > today = Right history
          | otherwise = do
              let current = either (const Nothing) Just (replay history)
              event <- decide context step.on (step.command current) current
              go (history <> [RecordedEvent {on = step.on, recordedAt = min now (UTCTime step.on tenInTheMorning), event}]) rest
    go [] steps

  -- In UTC. At that time it is the same day from Hawaii to New Zealand.
  tenInTheMorning = 10 * 60 * 60

data Setting = Setting
  { regions :: [Region]
  , opened :: Day
  , lastIssue :: Day
  , lastDayWithRules :: Day
  -- ^ Work must start and payment must fall due by this day, or no tax rule applies.
  }

-- | Something that is asked on a day. What exactly may depend on the invoice.
data Step = Step {on :: Day, command :: Maybe Invoice -> Command}

type Random = State StdGen

randomBetween :: Integer -> Integer -> Random Integer
randomBetween low high = state (uniformR (low, max low high))

pick :: NonEmpty a -> Random a
pick options = (options NonEmpty.!!) . fromInteger <$> randomBetween 0 (fromIntegral (length options) - 1)

-- | Pick with weights.
pickWeighted :: NonEmpty (Integer, a) -> Random a
pickWeighted = pick . (>>= \(times, a) -> a :| replicate (fromInteger times - 1) a)

-- | The steps of each invoice, in order of issue date.
generateInvoices :: Setting -> SampleYear -> Random [[Step]]
generateInvoices setting plan = do
  weights <- replicateM plan.invoices (randomBetween 40 200)
  let firstDay = yearStart plan.year
      daysOpen = diffDays setting.lastIssue firstDay
  issueDates <- sort <$> replicateM plan.invoices ((`addDays` firstDay) <$> randomBetween 0 daysOpen)
  for (zip issueDates weights) $ \(issued, weight) -> do
    content <- generateContent setting plan.business issued (roundNetTotal (share (weight % sum weights) plan.sales))
    drafted <- max firstDay . (`addDays` issued) . negate <$> randomBetween 0 6
    rest <- generateCustomerBehavior issued content
    pure (stepOn drafted (SaveDraft content) : stepOn issued Issue : rest)

-- | Large invoices come to round numbers.
roundNetTotal :: Money -> Money
roundNetTotal (Money net)
  | net >= 100000 = Money (net `div` 1000 * 1000)
  | otherwise = Money net

stepOn :: Day -> Command -> Step
stepOn day command = Step day (const command)

generateContent :: Setting -> Business -> Day -> Money -> Random InvoiceContent
generateContent setting business issued net = do
  (customer, place) <- pick (NonEmpty.zip customers (0 :| [1 ..]))
  days <- pick (14 :| [30, 30, 45])
  (Work from to, lineItems) <- case business of
    Projects -> project
    Subscriptions -> subscription shortPlans
    LongSubscriptions -> subscription longPlans
    ProjectsAndSubscriptions -> join (pick (project :| [subscription shortPlans]))
  pure
    InvoiceContent
      { customer = Customer {name = customer, region = cycle setting.regions !! place}
      , work = Work (clamp from) (max (clamp from) to)
      , lines = lineItems
      , paymentDays = fromInteger (min days (diffDays setting.lastDayWithRules issued))
      }
 where
  clamp = max setting.opened . min setting.lastDayWithRules

  project = do
    what <- pick ("Website design" :| ["Brand guidelines", "Product screens", "Design workshop", "Prototype"])
    work <- join . pick $
      -- Billed when it is finished.
      do
        ended <- (`addDays` issued) . negate <$> randomBetween 0 20
        len <- randomBetween 5 70
        pure (Work (addDays (negate len) ended) ended)
        :| [ do
              -- This month's work.
              pure (Work (monthStart issued) (monthEnd issued))
           , do
              -- Billed before it starts.
              start <- (`addDays` issued) <$> randomBetween 10 50
              len <- randomBetween 0 60
              pure (Work start (addDays len start))
           ]
    pure (work, LineItem {description = what, category = Category "itServices", net = max (Money 1) net} :| [])

  shortPlans = (3, ("Team plan, one year", 12)) :| [(1, ("Team plan, three months", 3))]
  longPlans = (1, ("Team plan, one year", 12)) :| [(1, ("Team plan, two years", 24)), (2, ("Team plan, three years", 36))]

  subscription plans = do
    start <- (`addDays` issued) <$> randomBetween 0 20
    (what, months) <- pickWeighted plans
    withSetup <- (== 1) <$> randomBetween 1 5
    let setup = share (1 / 10) net
        plan amount = LineItem {description = what, category = Category "software", net = amount}
        lineItems
          | withSetup = plan (net `minus` setup) :| [LineItem {description = "Setup", category = Category "itServices", net = setup}]
          | otherwise = plan net :| []
    pure (Work start (addDays (-1) (addGregorianMonthsClip months start)), lineItems)

-- | What happens after the invoice is issued.
generateCustomerBehavior :: Day -> InvoiceContent -> Random [Step]
generateCustomerBehavior issued content =
  join . pickWeighted $
    (50, inTime)
      :| [ (24, late)
         , (10, inParts)
         , (6, corrected)
         , (5, credited)
         , (3, pure [])
         , (2, (\d -> [stepOn (after d) (VoidInvoice "Order cancelled")]) <$> randomBetween 1 10)
         ]
 where
  after n = addDays n issued
  days = toInteger content.paymentDays

  inTime = (\d -> [payRest (after d)]) <$> randomBetween (min days 7) days
  late = (\d -> [payRest (after (days + d))]) <$> randomBetween 3 75
  inParts = do
    gap <- randomBetween 20 60
    pure [Step (after days) (RecordPayment . maybe mempty (share (1 / 2) . outstanding) . ifIssued), payRest (after (days + gap))]
  credited = do
    percent <- randomBetween 10 25
    d <- randomBetween 2 10
    let part invoice = CreditNote {amount = share (percent % 100) (grossTotal invoice), reason = "Delivered late"}
    pure [Step (after d) (IssueCreditNote . maybe (CreditNote mempty "") part . ifIssued), payRest (after (max d days))]
  corrected = do
    percent <- pick (85 :| [90, 110, 120])
    d <- randomBetween 2 9
    let better = content {lines = (\l -> l {net = share (percent % 100) l.net}) <$> content.lines}
    pure [stepOn (after d) (Edit better), stepOn (after (d + 1)) Reissue, payRest (after (max (d + 1) days))]

  payRest on = Step on (RecordPayment . maybe mempty outstanding . ifIssued)

  ifIssued = \case
    Just (Issued invoice) -> Just invoice
    _ -> Nothing

customers :: NonEmpty Text
customers =
  "Alder & Finch Books"
    :| [ "Blue Door Bakery"
       , "Cobalt Cycling Club"
       , "Dandelion Day Care"
       , "Eastgate Dental"
       , "Fable Toys"
       , "Greenhouse Theatre"
       , "Harbor Lights Hotel"
       , "Inkwell Printing"
       , "Juniper Vets"
       , "Kettle & Crumb"
       , "Lantern Travel"
       ]
