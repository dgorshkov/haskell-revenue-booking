module Main (main) where

import App.Demo (addDemo)
import App.Env
import App.Server (application)
import App.Store (migrate)
import Booking.RuleFiles (loadRuleBook)
import Control.Monad (void)
import Data.ByteString.Char8 qualified as Bytes
import Data.Maybe (fromMaybe)
import Data.Pool (defaultPoolConfig, newPool, withResource)
import Data.Time (getCurrentTime)
import Database.PostgreSQL.Simple (close, connectPostgreSQL)
import Network.Wai.Handler.Warp
import Network.Wai.Middleware.RequestLogger (logStdout)
import System.Environment (lookupEnv)
import System.IO (BufferMode (LineBuffering), hSetBuffering, stdout)
import System.Posix.Signals (Handler (Catch), installHandler, sigTERM)

-- | Settings come from DATABASE_URL and PORT. Rules and database scripts are read
-- from the current folder. An empty database is filled with the demo companies.
main :: IO ()
main = do
  hSetBuffering stdout LineBuffering
  database <- fromMaybe "postgres://localhost/revenue_booking" <$> lookupEnv "DATABASE_URL"
  port <- maybe 8080 read <$> lookupEnv "PORT"
  ruleBook <- loadRuleBook "rules" >>= either fail pure
  pool <- newPool (defaultPoolConfig (connectPostgreSQL (Bytes.pack database)) close 60 10)
  withResource pool (`migrate` "db")
  let env = Env {pool, ruleBook, now = getCurrentTime}
  addDemo env
  putStrLn ("Listening on http://localhost:" <> show port)
  runSettings (stoppable (setPort port defaultSettings)) (logStdout (application env))

-- | Asked to stop, take no new requests and finish the others, for five seconds at
-- most. In a container the server is process 1, and without this it would not stop.
stoppable :: Settings -> Settings
stoppable = setGracefulShutdownTimeout (Just 5) . setInstallShutdownHandler onRequest
 where
  onRequest stopListening = void (installHandler sigTERM (Catch stopListening) Nothing)
