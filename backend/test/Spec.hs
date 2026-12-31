module Main (main) where

import Booking.RuleFiles (loadRuleBook)
import InvoiceSpec qualified
import MoneySpec qualified
import RecognitionSpec qualified
import RulesSpec qualified
import SalesTaxSpec qualified
import Test.Hspec

main :: IO ()
main = hspec $ do
  describe "Money" MoneySpec.spec
  book <- runIO (loadRuleBook "rules" >>= either fail pure)
  describe "Rule book" (RulesSpec.spec book)
  describe "Invoice" InvoiceSpec.spec
  describe "Recognition" RecognitionSpec.spec
  describe "Sales tax" (SalesTaxSpec.spec book)
