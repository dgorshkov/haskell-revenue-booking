-- | Invoices that are made up: for the demo companies, and for anybody who asks.
module App.Demo (addDemo, addSample) where

import App.Env
import App.Problem
import App.Store
import App.Today
import App.Transaction
import Booking.Calendar (yearOf)
import Booking.DemoCompanies
import Booking.Samples
import Control.Monad (when)
import Control.Monad.Trans.Class (lift)
import Control.Monad.Trans.Except (ExceptT, runExceptT)
import Data.Foldable (for_)
import Data.Text qualified as Text
import Data.Time (Day, UTCTime)
import Database.PostgreSQL.Simple (Connection, withTransaction)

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
        companyId <- lift (addCompany db company)
        for_ years (addSample env db now today companyId)
  either (fail . Text.unpack . (.message)) pure result

addSample :: Env -> Connection -> UTCTime -> Day -> CompanyId -> SampleYear -> ExceptT Problem IO ()
addSample env db now today companyId plan = do
  company <- lockedCompany db companyId
  lastNumberUsed <- lift (countIssued db companyId plan.year)
  histories <- orProblem sampleProblem (generateSampleYear env.ruleBook company now today lastNumberUsed plan)
  lift (addHistories db companyId histories)
