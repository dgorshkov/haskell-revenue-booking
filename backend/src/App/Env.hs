-- | What the server works with.
module App.Env (Env (..)) where

import Booking.Rules (RuleBook)
import Data.Pool (Pool)
import Data.Time (UTCTime)
import Database.PostgreSQL.Simple (Connection)

data Env = Env
  { pool :: Pool Connection
  , ruleBook :: RuleBook
  , now :: IO UTCTime
  }
