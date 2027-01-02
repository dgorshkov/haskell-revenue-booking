// Generated from the Haskell types. Do not edit: run `cabal run typescript` instead.

export interface IAccrual {
  type: "Accrual";
  value: PrepaymentTreatment;
}

export interface IAccrualRule {
  dueCountsAsReceived: boolean;
  citation: Citation;
}

export interface IActivity {
  on: Day;
  recordedAt: Moment;
  kind: ActivityKind;
  amount: Money | null;
  note: string | null;
}

export interface IAlways {
  type: "Always";
  value: Cited;
}

export interface ICash {
  type: "Cash";
}

export interface ICitation {
  label: string;
  url: string;
}

export interface ICited {
  citation: Citation;
}

export interface ICompany {
  name: string;
  about: string;
  jurisdiction: Jurisdiction;
  kind: EntityKind;
  startedIn: number;
  wants: Basis;
  prepayments: Prepayments;
}

export interface ICompanyDetail {
  id: CompanyId;
  company: Company;
  currency: string;
}

export interface ICreateInvoiceRequest {
  requestId: UUID;
  on: Day;
  content: InvoiceContent;
}

export interface ICrossYearInvoice {
  invoiceId: InvoiceId;
  number: InvoiceNumber;
  customer: string;
  issuedOn: Day;
  netAfterCreditNotes: Money;
  recognizedBefore: Money;
  recognizedThisYear: Money;
  adjustedThisYear: Money;
  unrecognized: Money;
  awaiting: Awaiting | null;
}

export interface ICustomer {
  name: string;
  region: Region;
}

export interface IDatedCreditNote {
  on: Day;
  amount: Money;
  reason: string;
}

export interface IDatedPayment {
  on: Day;
  amount: Money;
}

export interface IDiscardEditRequest {
  version: number;
  on: Day;
}

export interface IGrossReceiptsTest {
  limit: Money;
  averageOverYears: number;
  citation: Citation;
}

export interface IGrossReceiptsTestResult {
  average: Money;
  limit: Money;
  overYears: number[];
  passed: boolean;
  citation: Citation;
}

export interface IIncomeRules {
  accrual: AccrualRule;
  cashMethod: {[k in EntityKind]?: CashAccess};
  prepayments: PrepaymentRule;
  methodChange: MethodChangeRule | null;
}

export interface IInstallment {
  changedIn: number;
  part: number;
  parts: number;
  amount: Money;
  acceleratedBy: Citation | null;
}

export interface IInvoiceContent {
  customer: Customer;
  work: Work;
  lines: LineItem[];
  paymentDays: number;
}

export interface IInvoiceDetail {
  id: InvoiceId;
  companyId: CompanyId;
  version: number;
  summary: Summary;
  content: InvoiceContent;
  pendingEdit: InvoiceContent | null;
  taxes: LineTax[][];
  payments: DatedPayment[];
  creditNotes: DatedCreditNote[];
  activity: Activity[];
  actions: Action[];
  recognition: RecognitionByMethod | null;
}

export interface IInvoiceListItem {
  id: InvoiceId;
  summary: Summary;
}

export interface IIssueCreditNoteRequest {
  version: number;
  on: Day;
  amount: Money;
  reason: string;
}

export interface IIssueRequest {
  version: number;
  on: Day;
}

export interface ILineItem {
  description: string;
  category: Category;
  net: Money;
}

export interface ILineTax {
  name: string;
  basisPoints: number;
  amount: Money;
  decidedOn: Day;
  citation: Citation;
}

export interface IMethodChangeRule {
  increaseOverYears: number;
  decreaseOverYears: number;
  restDueOnReturnToCash: Citation | null;
  citation: Citation;
}

export interface IMethodChangeSummary {
  previousMethod: Method;
  adjustment: Money;
  citation: Citation;
}

export interface IMethodDecision {
  wanted: Basis;
  method: Method;
  cashRule: CashAccess | null;
  receiptsTest: GrossReceiptsTestResult | null;
}

export interface IMonthTotal {
  month: number;
  fromInvoices: Money;
}

export interface INever {
  type: "Never";
  value: Cited;
}

export interface IPrepaymentRule {
  deferral: Deferral;
  citation: Citation;
}

export interface IPrepaymentTreatment {
  dueCountsAsReceived: boolean;
  deferral: Deferral;
}

export interface IProblem {
  kind: ProblemKind;
  message: string;
}

export interface IRatePeriod {
  from: Day;
  to: Day;
  basisPoints: number;
}

export interface IRecognitionByMethod {
  cash: RecognitionByYear;
  accrual: RecognitionByYear;
}

export interface IRecognitionByYear {
  years: YearAmount[];
  awaitingPayment: Money;
}

export interface IRecordPaymentRequest {
  version: number;
  on: Day;
  amount: Money;
}

export interface IReport {
  year: number;
  decision: MethodDecision;
  totals: Totals;
  months: MonthTotal[];
  entries: ReportEntry[];
  methodChange: MethodChangeSummary | null;
  installments: Installment[];
  crossYearInvoices: CrossYearInvoice[];
}

export interface IReportEntry {
  invoiceId: InvoiceId;
  number: InvoiceNumber;
  customer: string;
  on: Day;
  amount: Money;
  cause: Cause;
}

export interface IRuleChange {
  title: string;
  detail: string;
  citation: Citation;
}

export interface IRuleSet {
  jurisdiction: Jurisdiction;
  year: number;
  currency: string;
  changes: RuleChange[];
  income: IncomeRules;
  salesTax: SalesTaxRule[];
}

export interface ISalesTaxByRule {
  rule: SalesTaxRule;
  tax: Money;
  lineItems: TaxedLineItem[];
}

export interface ISalesTaxRule {
  name: string;
  region: Region;
  regionName: string;
  category: Category;
  categoryName: string;
  decidedBy: DecidedBy;
  rates: RatePeriod[];
  citation: Citation;
}

export interface ISampleYear {
  year: number;
  business: Business;
  netTotal: Money;
  invoices: number;
  seed: number;
}

export interface ISampleYearRequest {
  on: Day;
  plan: SampleYear;
}

export interface ISampleYearResult {
  added: number;
}

export interface ISaveContentRequest {
  version: number;
  on: Day;
  content: InvoiceContent;
}

export interface ISummary {
  status: Status;
  number: InvoiceNumber | null;
  customer: string;
  issuedOn: Day | null;
  dueOn: Day | null;
  netTotal: Money;
  salesTaxTotal: Money | null;
  grossTotal: Money | null;
  outstanding: Money | null;
  hasPendingEdit: boolean;
}

export interface ITaxedLineItem {
  invoiceId: InvoiceId;
  number: InvoiceNumber;
  customer: string;
  decidedOn: Day;
  net: Money;
  basisPoints: number;
  tax: Money;
}

export interface ITotals {
  fromInvoices: Money;
  fromAdjustments: Money;
  revenue: Money;
  salesTax: Money;
}

export interface IUpTo {
  type: "UpTo";
  value: GrossReceiptsTest;
}

export interface IVoidInvoiceRequest {
  version: number;
  on: Day;
  reason: string;
}

export interface IWork {
  from: Day;
  to: Day;
}

export interface IYearAmount {
  year: number;
  amount: Money;
}

export interface IYearOverview {
  year: number;
  decision: MethodDecision;
  totals: Totals;
}

export type AccrualRule = IAccrualRule;

export type Action = "Edit" | "Issue" | "DiscardEdit" | "RecordPayment" | "IssueCreditNote" | "VoidInvoice";

export type Activity = IActivity;

export type ActivityKind = "DraftSaved" | "Issued" | "EditSaved" | "EditDiscarded" | "Reissued" | "PaymentReceived" | "CreditNoteIssued" | "Voided";

export type Awaiting = "AwaitingPayment" | "AwaitingWork";

export type Basis = "CashBasis" | "AccrualBasis";

export type Business = "Projects" | "Subscriptions" | "LongSubscriptions" | "ProjectsAndSubscriptions";

export type CashAccess = IAlways | IUpTo | INever;

export type Cause = "PaymentReceived" | "PaymentFellDue" | "WorkDone" | "DeferralEnded" | "CreditNoteIssued";

export type Citation = ICitation;

export type Cited = ICited;

export type Company = ICompany;

export type CompanyDetail = ICompanyDetail;

export type CreateInvoiceRequest = ICreateInvoiceRequest;

export type CrossYearInvoice = ICrossYearInvoice;

export type Customer = ICustomer;

export type DatedCreditNote = IDatedCreditNote;

export type DatedPayment = IDatedPayment;

export type DecidedBy = "ServiceStart" | "PaymentDue" | "InvoiceDate";

export type Deferral = "NoDeferral" | "UntilEndOfNextYear" | "UntilEarned";

export type DiscardEditRequest = IDiscardEditRequest;

export type EntityKind = "Corporation" | "Individual";

export type GrossReceiptsTest = IGrossReceiptsTest;

export type GrossReceiptsTestResult = IGrossReceiptsTestResult;

export type IncomeRules = IIncomeRules;

export type Installment = IInstallment;

export type InvoiceContent = IInvoiceContent;

export type InvoiceDetail = IInvoiceDetail;

export type InvoiceListItem = IInvoiceListItem;

export type IssueCreditNoteRequest = IIssueCreditNoteRequest;

export type IssueRequest = IIssueRequest;

export type LineItem = ILineItem;

export type LineTax = ILineTax;

export type Method = ICash | IAccrual;

export type MethodChangeRule = IMethodChangeRule;

export type MethodChangeSummary = IMethodChangeSummary;

export type MethodDecision = IMethodDecision;

export type MonthTotal = IMonthTotal;

export type PrepaymentRule = IPrepaymentRule;

export type PrepaymentTreatment = IPrepaymentTreatment;

export type Prepayments = "IncludeOnReceipt" | "Defer";

export type Problem = IProblem;

export type ProblemKind = "Unreadable" | "NotFound" | "Conflict" | "Refused" | "Broken";

export type RatePeriod = IRatePeriod;

export type RecognitionByMethod = IRecognitionByMethod;

export type RecognitionByYear = IRecognitionByYear;

export type RecordPaymentRequest = IRecordPaymentRequest;

export type Report = IReport;

export type ReportEntry = IReportEntry;

export type RuleChange = IRuleChange;

export type RuleSet = IRuleSet;

export type SalesTaxByRule = ISalesTaxByRule;

export type SalesTaxRule = ISalesTaxRule;

export type SampleYear = ISampleYear;

export type SampleYearRequest = ISampleYearRequest;

export type SampleYearResult = ISampleYearResult;

export type SaveContentRequest = ISaveContentRequest;

export type Status = "Draft" | "Unpaid" | "PartlySettled" | "Overdue" | "Settled" | "Void";

export type Summary = ISummary;

export type TaxedLineItem = ITaxedLineItem;

export type Totals = ITotals;

export type VoidInvoiceRequest = IVoidInvoiceRequest;

export type Work = IWork;

export type YearAmount = IYearAmount;

export type YearOverview = IYearOverview;

export type Category = string;

export type CompanyId = number;

export type Day = string;

export type InvoiceId = number;

export type InvoiceNumber = string;

export type Jurisdiction = string;

export type Moment = string;

export type Money = number;

export type Region = string;

export type UUID = string;
