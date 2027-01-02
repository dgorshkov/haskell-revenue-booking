-- | Makes up what a year of invoices looks like: who buys what, and how they pay.
--
-- The result is only what is asked on which day. 'Booking.Samples' checks and runs it.
module Booking.Samples.Invent
  ( SampleYear (..)
  , Business (..)
  , Setting (..)
  , Step (..)
  , inventInvoices
  ) where

import Booking.Calendar
import Booking.Invoice
import Booking.Invoice.Decide (Command (..))
import Booking.Json
import Booking.Money
import Booking.Rules
import Control.Monad (join, replicateM)
import Control.Monad.Trans.State.Strict (State, evalState, state)
import Data.Aeson (FromJSON)
import Data.List (sort)
import Data.List.NonEmpty (NonEmpty (..))
import Data.List.NonEmpty qualified as NonEmpty
import Data.Ratio ((%))
import Data.Text (Text)
import Data.Time (Day, addDays, addGregorianMonthsClip, diffDays)
import Data.Time.Calendar (Year)
import Data.Traversable (for)
import GHC.Generics (Generic)
import System.Random (StdGen, mkStdGen, uniformR)

data SampleYear = SampleYear
  { year :: Year
  , business :: Business
  , netTotal :: Money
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

data Setting = Setting
  { regions :: [Region]
  , firstYear :: Year
  -- ^ Of the company.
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
inventInvoices :: Setting -> SampleYear -> [[Step]]
inventInvoices setting plan = flip evalState (mkStdGen plan.seed) $ do
  weights <- replicateM plan.invoices (randomBetween 40 200)
  let firstDay = yearStart plan.year
      daysOpen = diffDays setting.lastIssue firstDay
  issueDates <- sort <$> replicateM plan.invoices ((`addDays` firstDay) <$> randomBetween 0 daysOpen)
  for (zip issueDates weights) $ \(issuedOn, weight) -> do
    content <- inventContent setting plan.business issuedOn (roundNetTotal (share (weight % sum weights) plan.netTotal))
    draftedOn <- max firstDay . (`addDays` issuedOn) . negate <$> randomBetween 0 6
    later <- inventWhatFollows issuedOn content
    pure (stepOn draftedOn (SaveDraft content) : stepOn issuedOn Issue : later)

-- | Large invoices come to round numbers.
roundNetTotal :: Money -> Money
roundNetTotal (Money net)
  | net >= 100000 = Money (net `div` 1000 * 1000)
  | otherwise = Money net

stepOn :: Day -> Command -> Step
stepOn day command = Step day (const command)

inventContent :: Setting -> Business -> Day -> Money -> Random InvoiceContent
inventContent setting business issuedOn net = do
  (customer, position) <- pick (NonEmpty.zip customers (0 :| [1 ..]))
  daysToPay <- pick (14 :| [30, 30, 45])
  (Work from to, lineItems) <- case business of
    Projects -> project
    Subscriptions -> subscription shortPlans
    LongSubscriptions -> subscription longPlans
    ProjectsAndSubscriptions -> join (pick (project :| [subscription shortPlans]))
  pure
    InvoiceContent
      { customer = Customer {name = customer, region = cycle setting.regions !! position}
      , work = Work (clamp from) (max (clamp from) to)
      , lines = lineItems
      , paymentDays = fromInteger (min daysToPay (diffDays setting.lastDayWithRules issuedOn))
      }
 where
  clamp = max (yearStart setting.firstYear) . min setting.lastDayWithRules

  project = do
    description <- pick ("Website design" :| ["Brand guidelines", "Product screens", "Design workshop", "Prototype"])
    work <- join . pick $
      -- Billed when it is finished.
      do
        lastDay <- (`addDays` issuedOn) . negate <$> randomBetween 0 20
        len <- randomBetween 5 70
        pure (Work (addDays (negate len) lastDay) lastDay)
        :| [ do
              -- This month's work.
              pure (Work (monthStart issuedOn) (monthEnd issuedOn))
           , do
              -- Billed before it starts.
              start <- (`addDays` issuedOn) <$> randomBetween 10 50
              len <- randomBetween 0 60
              pure (Work start (addDays len start))
           ]
    pure (work, LineItem {description, category = Category "itServices", net = max (Money 1) net} :| [])

  shortPlans = (3, ("Team plan, one year", 12)) :| [(1, ("Team plan, three months", 3))]
  longPlans = (1, ("Team plan, one year", 12)) :| [(1, ("Team plan, two years", 24)), (2, ("Team plan, three years", 36))]

  subscription plans = do
    start <- (`addDays` issuedOn) <$> randomBetween 0 20
    (description, months) <- pickWeighted plans
    withSetup <- (== 1) <$> randomBetween 1 5
    let setup = share (1 / 10) net
        subscribed amount = LineItem {description, category = Category "software", net = amount}
        lineItems
          | withSetup = subscribed (net `minus` setup) :| [LineItem {description = "Setup", category = Category "itServices", net = setup}]
          | otherwise = subscribed net :| []
    pure (Work start (addDays (-1) (addGregorianMonthsClip months start)), lineItems)

-- | What happens after the invoice is issued.
inventWhatFollows :: Day -> InvoiceContent -> Random [Step]
inventWhatFollows issuedOn content =
  join . pickWeighted $
    (50, inTime)
      :| [ (24, late)
         , (10, inParts)
         , (6, afterCorrection)
         , (5, afterCreditNote)
         , (3, pure [])
         , (2, (\days -> [stepOn (after days) (VoidInvoice "Order cancelled")]) <$> randomBetween 1 10)
         ]
 where
  after days = addDays days issuedOn
  daysToPay = toInteger content.paymentDays

  inTime = (\days -> [payRest (after days)]) <$> randomBetween (min daysToPay 7) daysToPay
  late = (\days -> [payRest (after (daysToPay + days))]) <$> randomBetween 3 75
  inParts = do
    gap <- randomBetween 20 60
    pure [Step (after daysToPay) (RecordPayment . maybe mempty (share (1 / 2) . outstanding) . ifIssued), payRest (after (daysToPay + gap))]
  afterCreditNote = do
    percent <- randomBetween 10 25
    days <- randomBetween 2 10
    let creditNoteFor invoice = CreditNote {amount = share (percent % 100) (grossTotal invoice), reason = "Delivered late"}
    pure [Step (after days) (IssueCreditNote . maybe (CreditNote mempty "") creditNoteFor . ifIssued), payRest (after (max days daysToPay))]
  afterCorrection = do
    percent <- pick (85 :| [90, 110, 120])
    days <- randomBetween 2 9
    let corrected = content {lines = (\lineItem -> lineItem {net = share (percent % 100) lineItem.net}) <$> content.lines}
    pure [stepOn (after days) (Edit corrected), stepOn (after (days + 1)) Reissue, payRest (after (max (days + 1) daysToPay))]

  payRest on = Step on (RecordPayment . maybe mempty outstanding . ifIssued)

  ifIssued current = current >>= issuedInvoice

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
