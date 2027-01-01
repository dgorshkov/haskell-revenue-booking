module Main (main) where

import Booking.RuleFiles (loadRuleBook)
import BooksSpec qualified
import CanadaSpec qualified
import CompanySpec qualified
import InvoiceSpec qualified
import MoneySpec qualified
import RecognitionByYearSpec qualified
import RecognitionSpec qualified
import ReportSpec qualified
import RulesSpec qualified
import SalesTaxByRuleSpec qualified
import SalesTaxSpec qualified
import SamplesSpec qualified
import SummarySpec qualified
import Test.Hspec

main :: IO ()
main = hspec $ do
  describe "Money" MoneySpec.spec
  ruleBook <- runIO (loadRuleBook "rules" >>= either fail pure)
  describe "Rule book" (RulesSpec.spec ruleBook)
  describe "Company" (CompanySpec.spec ruleBook)
  describe "Invoice" InvoiceSpec.spec
  describe "Summary" SummarySpec.spec
  describe "Sales tax by rule" (SalesTaxByRuleSpec.spec ruleBook)
  describe "Recognition by year" RecognitionByYearSpec.spec
  describe "Recognition" RecognitionSpec.spec
  describe "Sales tax" (SalesTaxSpec.spec ruleBook)
  describe "Books" (BooksSpec.spec ruleBook)
  describe "Report" (ReportSpec.spec ruleBook)
  describe "Samples" (SamplesSpec.spec ruleBook)
  describe "The Canadian rules" (CanadaSpec.spec ruleBook)
