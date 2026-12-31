module Main (main) where

import Booking.RuleFiles (loadRuleBook)
import MoneySpec qualified
import RulesSpec qualified
import Test.Hspec

main :: IO ()
main = hspec $ do
  describe "Money" MoneySpec.spec
  book <- runIO (loadRuleBook "rules" >>= either fail pure)
  describe "Rule book" (RulesSpec.spec book)
