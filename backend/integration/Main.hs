module Main (main) where

import ApiSpec qualified
import Booking.RuleFiles (loadRuleBook)
import System.Environment (lookupEnv)
import Test.Hspec

main :: IO ()
main = do
  server <- lookupEnv "TEST_DATABASE_URL" >>= maybe (fail "Set TEST_DATABASE_URL to a Postgres server to test against.") pure
  ruleBook <- loadRuleBook "rules" >>= either fail pure
  hspec (ApiSpec.spec server ruleBook)
