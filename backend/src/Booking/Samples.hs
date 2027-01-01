{-# LANGUAGE PatternSynonyms #-}

-- | Invents a believable year of invoices.
--
-- A plan is turned into dated requests, and every request goes through
-- 'Booking.Invoice.Decide.decide' like a real one. So a sample cannot contain anything
-- that could not have happened.
module Booking.Samples
  ( SampleYear (..)
  , Business (..)
  , SampleError (..)
  , sampleYear
  , demoCompanies
  ) where

import Booking.Company
import Booking.Invoice
import Booking.Invoice.Decide
import Booking.Invoice.Event (Recorded (..))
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
import Data.Time
  ( Day
  , UTCTime (..)
  , addDays
  , addGregorianMonthsClip
  , diffDays
  , fromGregorian
  )
import Data.Time.Calendar (DayPeriod (periodLastDay), Year, pattern YearMonthDay)
import Data.Time.Calendar.Month (pattern YearMonth)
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
mostInvoices :: Int
mostInvoices = 500

-- | The least sales for each invoice, on average. The smallest invoice gets at least a
-- fifth of the average (see the weights in 'imagine'), which is then still 1.00.
leastSales :: Money
leastSales = Money 500

-- | The histories of a year's invoices, in order of invoice number. Nothing in them
-- is dated after today, or recorded later than now. The numbers continue after those already used that year.
sampleYear :: RuleBook -> Company -> UTCTime -> Day -> Int -> SampleYear -> Either SampleError [[Recorded]]
sampleYear book company now today used plan = do
  when (plan.year < company.startedIn || plan.year > lastYear) $ Left (YearNotOpen company.startedIn lastYear)
  when (plan.invoices < 1 || plan.invoices > mostInvoices) $ Left (TooManyOrFew mostInvoices)
  when (plan.sales < foldMap (const leastSales) [1 .. plan.invoices]) $ Left (SalesTooLow leastSales)
  zipWithM live [used + 1 ..] (evalState (imagine setting plan) (mkStdGen plan.seed))
 where
  covered = yearsCovered book company.jurisdiction
  lastYear = minimum (yearOf today : [maximum covered | not (null covered)])
  setting =
    Setting
      { regions = nub [r.region | Right rules <- [rulesFor book company.jurisdiction plan.year], r <- rules.salesTax]
      , opened = fromGregorian company.startedIn 1 1
      , lastIssue = min today (fromGregorian plan.year 12 31)
      , lastRuled = fromGregorian (maximum covered) 12 31
      }

  live position story = first NotPossible $ do
    let context =
          Context
            { today
            , booksOpenedIn = company.startedIn
            , nextNumber = invoiceNumber plan.year position
            , taxOn = salesTaxFor book company.jurisdiction
            }
        -- The current state is worked out from the events so far, as the API does.
        go done [] = Right done
        go done (next : rest)
          | next.on > today = Right done
          | otherwise = do
              let current = either (const Nothing) Just (replay done)
              event <- decide context next.on (next.request current) current
              go (done <> [Recorded {on = next.on, recordedAt = min now (UTCTime next.on tenInTheMorning), event}]) rest
    go [] story

  -- In UTC. At that time it is the same day from Hawaii to New Zealand.
  tenInTheMorning = 10 * 60 * 60

data Setting = Setting
  { regions :: [Region]
  , opened :: Day
  , lastIssue :: Day
  , lastRuled :: Day
  -- ^ Work must start and payment must fall due by this day, or no tax rule applies.
  }

-- | Something that is asked on a day. What exactly may depend on the invoice.
data Step = Step {on :: Day, request :: Maybe Invoice -> Command}

type Random = State StdGen

between :: Integer -> Integer -> Random Integer
between low high = state (uniformR (low, max low high))

pick :: NonEmpty a -> Random a
pick options = (options NonEmpty.!!) . fromInteger <$> between 0 (fromIntegral (length options) - 1)

-- | Pick with weights.
often :: NonEmpty (Integer, a) -> Random a
often = pick . (>>= \(times, a) -> a :| replicate (fromInteger times - 1) a)

-- | The story of each invoice, in order of issue date.
imagine :: Setting -> SampleYear -> Random [[Step]]
imagine setting plan = do
  weights <- replicateM plan.invoices (between 40 200)
  let firstDay = fromGregorian plan.year 1 1
      daysOpen = diffDays setting.lastIssue firstDay
  issueDates <- sort <$> replicateM plan.invoices ((`addDays` firstDay) <$> between 0 daysOpen)
  for (zip issueDates weights) $ \(issued, weight) -> do
    terms <- imagineTerms setting plan.business issued (roundPrice (share (weight % sum weights) plan.sales))
    drafted <- max firstDay . (`addDays` issued) . negate <$> between 0 6
    rest <- imagineCustomer issued terms
    pure (step drafted (SaveDraft terms) : step issued Issue : rest)

-- | Large prices are round numbers.
roundPrice :: Money -> Money
roundPrice (Money price)
  | price >= 100000 = Money (price `div` 1000 * 1000)
  | otherwise = Money price

step :: Day -> Command -> Step
step on command = Step on (const command)

imagineTerms :: Setting -> Business -> Day -> Money -> Random Terms
imagineTerms setting business issued price = do
  (customer, place) <- pick (NonEmpty.zip customers (0 :| [1 ..]))
  days <- pick (14 :| [30, 30, 45])
  (Work from to, priced) <- case business of
    Projects -> project
    Subscriptions -> subscription shortPlans
    LongSubscriptions -> subscription longPlans
    ProjectsAndSubscriptions -> join (pick (project :| [subscription shortPlans]))
  pure
    Terms
      { customer = Customer {name = customer, region = cycle setting.regions !! place}
      , work = Work (clamp from) (max (clamp from) to)
      , lines = priced
      , paymentDays = fromInteger (min days (diffDays setting.lastRuled issued))
      }
 where
  clamp = max setting.opened . min setting.lastRuled

  project = do
    what <- pick ("Website design" :| ["Brand guidelines", "Product screens", "Design workshop", "Prototype"])
    work <- join . pick $
      -- Billed when it is finished.
      do
        ended <- (`addDays` issued) . negate <$> between 0 20
        len <- between 5 70
        pure (Work (addDays (negate len) ended) ended)
        :| [ do
              -- This month's work.
              let YearMonthDay y m _ = issued
              pure (Work (fromGregorian y m 1) (periodLastDay (YearMonth y m)))
           , do
              -- Billed before it starts.
              start <- (`addDays` issued) <$> between 10 50
              len <- between 0 60
              pure (Work start (addDays len start))
           ]
    pure (work, Line {description = what, category = Category "itServices", net = max (Money 1) price} :| [])

  shortPlans = (3, ("Team plan, one year", 12)) :| [(1, ("Team plan, three months", 3))]
  longPlans = (1, ("Team plan, one year", 12)) :| [(1, ("Team plan, two years", 24)), (2, ("Team plan, three years", 36))]

  subscription plans = do
    start <- (`addDays` issued) <$> between 0 20
    (what, months) <- often plans
    withSetup <- (== 1) <$> between 1 5
    let setup = share (1 / 10) price
        plan amount = Line {description = what, category = Category "software", net = amount}
        priced
          | withSetup = plan (price `minus` setup) :| [Line {description = "Setup", category = Category "itServices", net = setup}]
          | otherwise = plan price :| []
    pure (Work start (addDays (-1) (addGregorianMonthsClip months start)), priced)

-- | What happens after the invoice is sent.
imagineCustomer :: Day -> Terms -> Random [Step]
imagineCustomer issued terms =
  join . often $
    (50, inTime)
      :| [ (24, late)
         , (10, inParts)
         , (6, corrected)
         , (5, credited)
         , (3, pure [])
         , (2, (\d -> [step (after d) (VoidInvoice "Order cancelled")]) <$> between 1 10)
         ]
 where
  after n = addDays n issued
  days = toInteger terms.paymentDays

  inTime = (\d -> [payRest (after d)]) <$> between (min days 7) days
  late = (\d -> [payRest (after (days + d))]) <$> between 3 75
  inParts = do
    gap <- between 20 60
    pure [Step (after days) (RecordPayment . maybe mempty (share (1 / 2) . outstanding) . sent), payRest (after (days + gap))]
  credited = do
    percent <- between 10 25
    d <- between 2 10
    let part invoice = Credit {amount = share (percent % 100) (gross invoice), reason = "Delivered late"}
    pure [Step (after d) (GiveCredit . maybe (Credit mempty "") part . sent), payRest (after (max d days))]
  corrected = do
    percent <- pick (85 :| [90, 110, 120])
    d <- between 2 9
    let better = terms {lines = (\l -> l {net = share (percent % 100) l.net}) <$> terms.lines}
    pure [step (after d) (Edit better), step (after (d + 1)) Reissue, payRest (after (max (d + 1) days))]

  payRest on = Step on (RecordPayment . maybe mempty outstanding . sent)

  sent = \case
    Just (Live invoice) -> Just invoice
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

-- | Four companies that show what the rules do, with a sample for each year up to
-- and including this one.
demoCompanies :: Year -> [(Company, [SampleYear])]
demoCompanies thisYear =
  [ demo 100 studio Projects 30 [180, 150, 210, 260, 300, 340, 390, 430]
  , demo 200 software Subscriptions 40 [600, 900, 1400, 1900, 2600, 3200, 3900, 4700]
  , demo 300 growing ProjectsAndSubscriptions 50 [5000, 9000, 16000, 28000, 36000, 46000, 55000, 63000]
  , demo 400 canadian LongSubscriptions 40 [500, 800, 1200, 1700, 2300, 2900, 3500, 4200]
  ]
 where
  demo seeds company business invoices thousands =
    ( company
    , [ SampleYear {year, business, sales = Money (n * 100000), invoices, seed = seeds + fromInteger year}
      | (year, n) <- zip [company.startedIn .. thisYear] thousands
      ]
    )

  studio =
    Company
      { name = "Fernhill Design"
      , about = "A small studio. Counts income when the money arrives."
      , jurisdiction = Jurisdiction "US"
      , kind = Corporation
      , startedIn = 2019
      , wants = CashBasis
      , prepayments = Defer
      }
  software =
    studio
      { name = "Plainsail Software"
      , about = "Sells yearly plans paid up front. Uses accrual and defers what it has not earned."
      , wants = AccrualBasis
      }
  growing =
    studio
      { name = "Quickstep Systems"
      , about = "Wants the cash method, but outgrows the limit."
      }
  canadian =
    studio
      { name = "Tamarack Software"
      , about = "Sells plans of up to three years, paid up front. Wants the cash method, which Canada does not allow."
      , jurisdiction = Jurisdiction "CA"
      }
