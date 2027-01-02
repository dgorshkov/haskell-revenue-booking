{-# LANGUAGE TemplateHaskell #-}
{-# OPTIONS_GHC -Wno-orphans #-}

-- | Prints the API's types as TypeScript, so that the frontend cannot drift away
-- from the backend. CI fails when the generated file is out of date.
module Main (main) where

import App.Api
import App.Problem
import App.Store
import Booking.Activity (Activity, ActivityKind, DatedCreditNote, DatedPayment)
import Booking.Company
import Booking.CrossYear
import Booking.Invoice
import Booking.Invoice.Action
import Booking.Json
import Booking.MethodChange
import Booking.MethodDecision
import Booking.Money
import Booking.Recognition
import Booking.RecognitionByYear
import Booking.Report
import Booking.Rules
import Booking.SalesTaxByRule
import Booking.Samples (Business, SampleYear)
import Booking.Summary
import Data.Aeson.TypeScript.Recursive (getTypeScriptDeclarationsRecursively)
import Data.Aeson.TypeScript.TH
import Data.List (nub, sort)
import Data.Proxy (Proxy (..))
import Data.Scientific (Scientific)
import Data.Time (Day, UTCTime)
import Data.UUID.Types (UUID)

-- Bare numbers and strings in JSON keep their own name in TypeScript.

alias :: String -> String -> [TSDeclaration]
alias name meaning = [TSRawDeclaration ("export type " <> name <> " = " <> meaning <> ";")]

instance TypeScript Money where
  getTypeScriptType _ = "Money"
  getTypeScriptDeclarations _ = alias "Money" "number"

instance TypeScript Day where
  getTypeScriptType _ = "Day"
  getTypeScriptDeclarations _ = alias "Day" "string"

instance TypeScript UTCTime where
  getTypeScriptType _ = "Moment"
  getTypeScriptDeclarations _ = alias "Moment" "string"

instance TypeScript UUID where
  getTypeScriptType _ = "UUID"
  getTypeScriptDeclarations _ = alias "UUID" "string"

instance TypeScript CompanyId where
  getTypeScriptType _ = "CompanyId"
  getTypeScriptDeclarations _ = alias "CompanyId" "number"

instance TypeScript InvoiceId where
  getTypeScriptType _ = "InvoiceId"
  getTypeScriptDeclarations _ = alias "InvoiceId" "number"

instance TypeScript InvoiceNumber where
  getTypeScriptType _ = "InvoiceNumber"
  getTypeScriptDeclarations _ = alias "InvoiceNumber" "string"

instance TypeScript Jurisdiction where
  getTypeScriptType _ = "Jurisdiction"
  getTypeScriptDeclarations _ = alias "Jurisdiction" "string"

instance TypeScript Region where
  getTypeScriptType _ = "Region"
  getTypeScriptDeclarations _ = alias "Region" "string"

instance TypeScript Scientific where
  getTypeScriptType _ = "number"

instance TypeScript Category where
  getTypeScriptType _ = "Category"
  getTypeScriptDeclarations _ = alias "Category" "string"

concat
  <$> traverse
    (deriveTypeScript plainOptions)
    [ ''Citation
    , ''RuleChange
    , ''Cited
    , ''EntityKind
    , ''GrossReceiptsTest
    , ''AccrualRule
    , ''Deferral
    , ''PrepaymentRule
    , ''MethodChangeRule
    , ''DecidedBy
    , ''RatePeriod
    , ''SalesTaxRule
    ]
deriveTypeScript taggedOptions ''CashAccess
concat <$> traverse (deriveTypeScript plainOptions) [''IncomeRules, ''RuleSet]

concat
  <$> traverse
    (deriveTypeScript plainOptions)
    [''Prepayments, ''Basis, ''Company, ''CompanyDetail]

concat
  <$> traverse
    (deriveTypeScript plainOptions)
    [ ''Customer
    , ''LineItem
    , ''Work
    , ''InvoiceContent
    , ''LineTax
    ]

instance TypeScript LineTaxes where
  getTypeScriptType _ = "LineTax[]"
  getParentTypes _ = [TSType (Proxy @LineTax)]

deriveTypeScript plainOptions ''PrepaymentTreatment
deriveTypeScript taggedOptions ''Method
concat
  <$> traverse
    (deriveTypeScript plainOptions)
    [ ''Status
    , ''ActivityKind
    , ''Activity
    , ''DatedPayment
    , ''DatedCreditNote
    , ''Summary
    , ''CreateInvoiceRequest
    , ''SaveContentRequest
    , ''IssueRequest
    , ''DiscardEditRequest
    , ''RecordPaymentRequest
    , ''IssueCreditNoteRequest
    , ''VoidInvoiceRequest
    , ''Business
    , ''SampleYear
    , ''SampleYearRequest
    , ''SampleYearResult
    , ''InvoiceListItem
    , ''Action
    , ''YearAmount
    , ''RecognitionByYear
    , ''RecognitionByMethod
    , ''InvoiceDetail
    , ''Cause
    , ''GrossReceiptsTestResult
    , ''MethodDecision
    , ''Installment
    , ''Totals
    , ''MonthTotal
    , ''ReportEntry
    , ''Awaiting
    , ''CrossYearInvoice
    , ''MethodChangeSummary
    , ''Report
    , ''YearOverview
    , ''TaxedLineItem
    , ''SalesTaxByRule
    , ''ProblemKind
    , ''Problem
    ]

main :: IO ()
main = do
  putStrLn "// Generated from the Haskell types. Do not edit: run `cabal run typescript` instead.\n"
  putStrLn (formatTSDeclarations' options (sort (nub declarations)))
 where
  options = defaultFormattingOptions {exportMode = ExportEach}
  declarations =
    concat
      [ getTypeScriptDeclarationsRecursively (Proxy @RuleSet)
      , getTypeScriptDeclarationsRecursively (Proxy @CompanyDetail)
      , getTypeScriptDeclarationsRecursively (Proxy @CreateInvoiceRequest)
      , getTypeScriptDeclarationsRecursively (Proxy @SaveContentRequest)
      , getTypeScriptDeclarationsRecursively (Proxy @IssueRequest)
      , getTypeScriptDeclarationsRecursively (Proxy @DiscardEditRequest)
      , getTypeScriptDeclarationsRecursively (Proxy @RecordPaymentRequest)
      , getTypeScriptDeclarationsRecursively (Proxy @IssueCreditNoteRequest)
      , getTypeScriptDeclarationsRecursively (Proxy @VoidInvoiceRequest)
      , getTypeScriptDeclarationsRecursively (Proxy @SampleYearRequest)
      , getTypeScriptDeclarationsRecursively (Proxy @SampleYearResult)
      , getTypeScriptDeclarationsRecursively (Proxy @InvoiceListItem)
      , getTypeScriptDeclarationsRecursively (Proxy @InvoiceDetail)
      , getTypeScriptDeclarationsRecursively (Proxy @Report)
      , getTypeScriptDeclarationsRecursively (Proxy @YearOverview)
      , getTypeScriptDeclarationsRecursively (Proxy @SalesTaxByRule)
      , getTypeScriptDeclarationsRecursively (Proxy @Problem)
      ]
