module Main (main) where

import Booking.RuleFiles (loadRuleBook)
import BooksSpec qualified
import CanadaSpec qualified
import CompanySpec qualified
import InvoiceSpec qualified
import MoneySpec qualified
import RecognitionSpec qualified
import ReportSpec qualified
import RulesSpec qualified
import SalesTaxSpec qualified
import SamplesSpec qualified
import SummarySpec qualified
import TaxUseSpec qualified
import YearsSpec qualified
import Test.Hspec

main :: IO ()
main = hspec $ do
  describe "Money" MoneySpec.spec
  book <- runIO (loadRuleBook "rules" >>= either fail pure)
  describe "Rule book" (RulesSpec.spec book)
  describe "Company" (CompanySpec.spec book)
  describe "Invoice" InvoiceSpec.spec
  describe "Summary" SummarySpec.spec
  describe "Use of sales tax rules" (TaxUseSpec.spec book)
  describe "Years" YearsSpec.spec
  describe "Recognition" RecognitionSpec.spec
  describe "Sales tax" (SalesTaxSpec.spec book)
  describe "Books" (BooksSpec.spec book)
  describe "Report" (ReportSpec.spec book)
  describe "Samples" (SamplesSpec.spec book)
  describe "The Canadian rules" (CanadaSpec.spec book)
