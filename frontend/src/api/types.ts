// Generated from the Haskell types. Do not edit: run `cabal run typescript` instead.

export interface IAccrual {
  type: "Accrual";
  value: Timing;
}

export interface IAccrualRule {
  dueCountsAsReceived: boolean;
  citation: Citation;
}

export interface IActivity {
  on: Day;
  recordedAt: Moment;
  what: What;
  amount: Money | null;
  note: string | null;
}

export interface IAdded {
  added: number;
}

export interface IAlways {
  type: "Always";
  value: Cited;
}

export interface IByMethod {
  cash: Spread;
  accrual: Spread;
}

export interface ICash {
  type: "Cash";
}

export interface IChange {
  title: string;
  detail: string;
  citation: Citation;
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

export interface ICompanyEntry {
  id: CompanyId;
  company: Company;
  currency: string;
}

export interface ICreditNote {
  on: Day;
  amount: Money;
  reason: string;
}

export interface ICrossing {
  invoice: InvoiceId;
  number: InvoiceNumber;
  customer: string;
  issuedOn: Day;
  price: Money;
  before: Money;
  here: Money;
  adjusted: Money;
  remaining: Money;
  awaiting: Awaiting | null;
}

export interface ICustomer {
  name: string;
  region: Region;
}

export interface IDecision {
  wanted: Basis;
  method: Method;
  cashRule: CashAccess | null;
  test: TestResult | null;
}

export interface IDiscarding {
  version: number;
  on: Day;
}

export interface IDraftChange {
  version: number;
  on: Day;
  terms: Terms;
}

export interface IIncomeRules {
  accrual: AccrualRule;
  cashMethod: {[k in EntityKind]?: CashAccess};
  prepayments: PrepaymentRule;
  methodChange: MethodChangeRule | null;
}

export interface IInstalment {
  changedIn: number;
  part: number;
  parts: number;
  amount: Money;
  broughtForward: Citation | null;
}

export interface IInvoiceDetail {
  id: InvoiceId;
  company: CompanyId;
  version: number;
  summary: Summary;
  terms: Terms;
  draft: Terms | null;
  taxes: LineTax[][];
  payments: Payment[];
  credits: CreditNote[];
  activity: Activity[];
  actions: Action[];
  counts: ByMethod | null;
}

export interface IInvoiceEntry {
  id: InvoiceId;
  summary: Summary;
}

export interface IIssuing {
  version: number;
  on: Day;
}

export interface ILine {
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

export interface IMonthTotal {
  month: number;
  sales: Money;
}

export interface INever {
  type: "Never";
  value: Cited;
}

export interface INewCredit {
  version: number;
  on: Day;
  amount: Money;
  reason: string;
}

export interface INewInvoice {
  request: UUID;
  on: Day;
  terms: Terms;
}

export interface INewPayment {
  version: number;
  on: Day;
  amount: Money;
}

export interface INewSampleYear {
  on: Day;
  plan: SampleYear;
}

export interface IPayment {
  on: Day;
  amount: Money;
}

export interface IPrepaymentRule {
  deferral: Deferral;
  citation: Citation;
}

export interface IProblem {
  reason: Reason;
  message: string;
}

export interface IRatePeriod {
  from: Day;
  to: Day;
  basisPoints: number;
}

export interface IReceiptsTest {
  limit: Money;
  averageOverYears: number;
  citation: Citation;
}

export interface IReport {
  year: number;
  decision: Decision;
  totals: Totals;
  months: MonthTotal[];
  lines: ReportLine[];
  switch: Switch | null;
  instalments: Instalment[];
  crossing: Crossing[];
}

export interface IReportLine {
  invoice: InvoiceId;
  number: InvoiceNumber;
  customer: string;
  on: Day;
  amount: Money;
  cause: Cause;
}

export interface IRuleSet {
  jurisdiction: Jurisdiction;
  year: number;
  currency: string;
  changes: Change[];
  income: IncomeRules;
  salesTax: SalesTaxRule[];
}

export interface IRuleUse {
  rule: SalesTaxRule;
  tax: Money;
  lines: TaxedLine[];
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
  sales: Money;
  invoices: number;
  seed: number;
}

export interface ISpread {
  years: YearAmount[];
  waiting: Money;
}

export interface ISummary {
  status: Status;
  number: InvoiceNumber | null;
  customer: string;
  issuedOn: Day | null;
  dueOn: Day | null;
  net: Money;
  tax: Money;
  gross: Money;
  outstanding: Money;
  editWaiting: boolean;
}

export interface ISwitch {
  previously: Method;
  total: Money;
  citation: Citation;
}

export interface ITaxedLine {
  invoice: InvoiceId;
  number: InvoiceNumber;
  customer: string;
  decidedOn: Day;
  net: Money;
  basisPoints: number;
  tax: Money;
}

export interface ITerms {
  customer: Customer;
  work: Work;
  lines: Line[];
  paymentDays: number;
}

export interface ITestResult {
  average: Money;
  limit: Money;
  overYears: number[];
  passed: boolean;
  citation: Citation;
}

export interface ITiming {
  dueCountsAsReceived: boolean;
  deferral: Deferral;
}

export interface ITotals {
  sales: Money;
  adjustment: Money;
  revenue: Money;
  salesTax: Money;
}

export interface IUpTo {
  type: "UpTo";
  value: ReceiptsTest;
}

export interface IVoiding {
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

export interface IYearInShort {
  year: number;
  decision: Decision;
  totals: Totals;
}

export type AccrualRule = IAccrualRule;

export type Action = "ChangeTerms" | "SendInvoice" | "DropChange" | "TakePayment" | "CreditCustomer" | "CancelInvoice";

export type Activity = IActivity;

export type Added = IAdded;

export type Awaiting = "AwaitingPayment" | "AwaitingWork";

export type Basis = "CashBasis" | "AccrualBasis";

export type Business = "Projects" | "Subscriptions" | "LongSubscriptions" | "ProjectsAndSubscriptions";

export type ByMethod = IByMethod;

export type CashAccess = IAlways | IUpTo | INever;

export type Cause = "PaymentArrived" | "PaymentFellDue" | "WorkDone" | "DeferralEnded" | "CreditGiven";

export type Change = IChange;

export type Citation = ICitation;

export type Cited = ICited;

export type Company = ICompany;

export type CompanyEntry = ICompanyEntry;

export type CreditNote = ICreditNote;

export type Crossing = ICrossing;

export type Customer = ICustomer;

export type DecidedBy = "ServiceStart" | "PaymentDue" | "InvoiceDate";

export type Decision = IDecision;

export type Deferral = "NoDeferral" | "UntilEndOfNextYear" | "UntilEarned";

export type Discarding = IDiscarding;

export type DraftChange = IDraftChange;

export type EntityKind = "Corporation" | "Individual";

export type IncomeRules = IIncomeRules;

export type Instalment = IInstalment;

export type InvoiceDetail = IInvoiceDetail;

export type InvoiceEntry = IInvoiceEntry;

export type Issuing = IIssuing;

export type Line = ILine;

export type LineTax = ILineTax;

export type Method = ICash | IAccrual;

export type MethodChangeRule = IMethodChangeRule;

export type MonthTotal = IMonthTotal;

export type NewCredit = INewCredit;

export type NewInvoice = INewInvoice;

export type NewPayment = INewPayment;

export type NewSampleYear = INewSampleYear;

export type Payment = IPayment;

export type PrepaymentRule = IPrepaymentRule;

export type Prepayments = "IncludeOnReceipt" | "Defer";

export type Problem = IProblem;

export type RatePeriod = IRatePeriod;

export type Reason = "Unreadable" | "NotFound" | "Conflict" | "Refused" | "Broken";

export type ReceiptsTest = IReceiptsTest;

export type Report = IReport;

export type ReportLine = IReportLine;

export type RuleSet = IRuleSet;

export type RuleUse = IRuleUse;

export type SalesTaxRule = ISalesTaxRule;

export type SampleYear = ISampleYear;

export type Spread = ISpread;

export type Status = "NotSent" | "Unpaid" | "PartlyPaid" | "Overdue" | "Settled" | "Cancelled";

export type Summary = ISummary;

export type Switch = ISwitch;

export type TaxedLine = ITaxedLine;

export type Terms = ITerms;

export type TestResult = ITestResult;

export type Timing = ITiming;

export type Totals = ITotals;

export type Voiding = IVoiding;

export type What = "DraftSaved" | "Sent" | "ChangeSaved" | "ChangeDiscarded" | "SentAgain" | "Paid" | "Credited" | "Voided";

export type Work = IWork;

export type YearAmount = IYearAmount;

export type YearInShort = IYearInShort;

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
