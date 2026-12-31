module Main (main) where

import App.Api (Env (..), addDemo, application)
import App.Store (migrate)
import Booking.RuleFiles (loadRuleBook)
import Data.ByteString.Char8 qualified as Bytes
import Data.Maybe (fromMaybe)
import Data.Pool (defaultPoolConfig, newPool, withResource)
import Data.Time (getCurrentTime)
import Database.PostgreSQL.Simple (close, connectPostgreSQL)
import Network.Wai.Handler.Warp (run)
import Network.Wai.Middleware.RequestLogger (logStdout)
import System.Environment (lookupEnv)
import System.IO (BufferMode (LineBuffering), hSetBuffering, stdout)

-- | Settings come from DATABASE_URL and PORT. Rules and database scripts are read
-- from the current folder. An empty database is filled with the demo companies.
main :: IO ()
main = do
  hSetBuffering stdout LineBuffering
  database <- fromMaybe "postgres://localhost/revenue_booking" <$> lookupEnv "DATABASE_URL"
  port <- maybe 8080 read <$> lookupEnv "PORT"
  book <- loadRuleBook "rules" >>= either fail pure
  pool <- newPool (defaultPoolConfig (connectPostgreSQL (Bytes.pack database)) close 60 10)
  withResource pool (`migrate` "db")
  let env = Env {pool, book, now = getCurrentTime}
  addDemo env
  putStrLn ("Listening on http://localhost:" <> show port)
  run port (logStdout (application env))
