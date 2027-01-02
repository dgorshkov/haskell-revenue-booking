{-# LANGUAGE DeriveAnyClass #-}

-- | Use the database, and stop with a 'Problem' when something is not possible.
module App.Transaction
  ( Stops (..)
  , orProblem
  , orNotFound
  , onDatabase
  , inTransaction
  , lockedCompany
  ) where

import App.Env
import App.Problem
import App.Store
import Booking.Company (Company)
import Control.Exception (Exception, throwIO, try)
import Control.Monad.IO.Class (MonadIO, liftIO)
import Control.Monad.Trans.Class (lift)
import Control.Monad.Trans.Except (ExceptT, runExceptT, throwE)
import Data.Text (Text)
import Database.PostgreSQL.Simple (Connection, withTransaction)
import Servant (Handler, throwError)

-- | Problems can stop a request inside a transaction as well as outside one.
class (MonadIO m) => Stops m where
  stop :: Problem -> m a

instance Stops Handler where
  stop = throwError . toServerError

instance Stops (ExceptT Problem IO) where
  stop = throwE

orProblem :: (Stops m) => (e -> Problem) -> Either e a -> m a
orProblem explain = either (stop . explain) pure

orNotFound :: (Stops m) => Text -> IO (Maybe a) -> m a
orNotFound what look = liftIO look >>= maybe (stop (Problem NotFound ("There is no such " <> what <> "."))) pure

onDatabase :: Env -> (Connection -> IO a) -> Handler a
onDatabase env = liftIO . withDatabase env.pool

-- | Nothing is written when the action stops with a problem.
inTransaction :: Env -> (Connection -> ExceptT Problem IO a) -> Handler a
inTransaction env action = do
  result <- liftIO . withDatabase env.pool $ \db ->
    try (withTransaction db (runExceptT (action db) >>= either (throwIO . Stopped) pure))
  either (\(Stopped p) -> stop p) pure result

-- | A company that nobody else can change until the transaction ends.
lockedCompany :: Connection -> CompanyId -> ExceptT Problem IO Company
lockedCompany db companyId = lift (lockCompany db companyId) *> orNotFound "company" (findCompany db companyId)

newtype Stopped = Stopped Problem
  deriving stock (Show)
  deriving anyclass (Exception)
