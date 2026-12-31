// Generated from the Haskell types. Do not edit: run `cabal run typescript` instead.

export interface IAccrual {
  type: "Accrual";
  value: Prepayments;
}

export interface IAlways {
  type: "Always";
  value: Cited;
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
}

export interface ICredit {
  amount: Money;
  reason: string;
}

export interface ICredited {
  type: "Credited";
  value: Credit;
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
  test: TestResult | null;
}

export interface IDrafted {
  type: "Drafted";
  value: Terms;
}

export interface IEdit {
  type: "Edit";
  value: Terms;
}

export interface IEdited {
  type: "Edited";
  value: Terms;
}

export interface IGiveCredit {
  type: "GiveCredit";
  value: Credit;
}

export interface IIncomeRules {
  accrual: Cited;
  cashMethod: {[k in EntityKind]?: CashAccess};
  prepayments: PrepaymentRule;
  methodChange: MethodChangeRule;
}

export interface IInstalment {
  changedIn: number;
  part: number;
  parts: number;
  amount: Money;
}

export interface IInvoiceDetail {
  id: InvoiceId;
  company: CompanyId;
  summary: Summary;
  terms: Terms;
  pendingEdit: Terms | null;
  taxes: LineTax[];
  history: Recorded[];
}

export interface IInvoiceEntry {
  id: InvoiceId;
  summary: Summary;
}

export interface IInvoiceRequest {
  on: Day;
  eventsSeen: number;
  command: Command;
}

export interface IIssue {
  type: "Issue";
}

export interface IIssued {
  type: "Issued";
  value: IssuedAs;
}

export interface IIssuedAs {
  number: InvoiceNumber;
  terms: Terms;
  taxes: LineTax[];
}

export interface ILine {
  description: string;
  category: Category;
  net: Money;
}

export interface ILineTax {
  basisPoints: number;
  amount: Money;
  decidedOn: Day;
  citation: Citation;
}

export interface IMethodChangeRule {
  increaseOverYears: number;
  decreaseOverYears: number;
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

export interface INewInvoice {
  on: Day;
  terms: Terms;
}

export interface IPaymentReceived {
  type: "PaymentReceived";
  value: Money;
}

export interface IPrepaymentRule {
  mayDefer: boolean;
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

export interface IRecordPayment {
  type: "RecordPayment";
  value: Money;
}

export interface IRecorded {
  on: Day;
  recordedAt: Moment;
  event: Event;
}

export interface IReissue {
  type: "Reissue";
}

export interface IReissued {
  type: "Reissued";
  value: ReissuedAs;
}

export interface IReissuedAs {
  terms: Terms;
  taxes: LineTax[];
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

export interface ISalesTaxRule {
  region: Region;
  regionName: string;
  category: Category;
  categoryName: string;
  decidedBy: DecidedBy;
  rates: RatePeriod[];
  citation: Citation;
}

export interface ISaveDraft {
  type: "SaveDraft";
  value: Terms;
}

export interface ISaved {
  type: "Saved";
  value: Terms;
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

export interface IVoidInvoice {
  type: "VoidInvoice";
  value: string;
}

export interface IVoided {
  type: "Voided";
  value: string;
}

export interface IWork {
  from: Day;
  to: Day;
}

export interface IYearInShort {
  year: number;
  decision: Decision;
  totals: Totals;
}

export type Awaiting = "AwaitingPayment" | "AwaitingWork";

export type Basis = "CashBasis" | "AccrualBasis";

export type CashAccess = IAlways | IUpTo | INever;

export type Cause = "PaymentArrived" | "PaymentFellDue" | "WorkDone" | "DeferralEnded" | "CreditGiven";

export type Change = IChange;

export type Citation = ICitation;

export type Cited = ICited;

export type Command = ISaveDraft | IIssue | IEdit | IReissue | IRecordPayment | IGiveCredit | IVoidInvoice;

export type Company = ICompany;

export type CompanyEntry = ICompanyEntry;

export type Credit = ICredit;

export type Crossing = ICrossing;

export type Customer = ICustomer;

export type DecidedBy = "ServiceStart" | "PaymentDue";

export type Decision = IDecision;

export type EntityKind = "Corporation" | "Individual";

export type Event = IDrafted | ISaved | IIssued | IEdited | IReissued | IPaymentReceived | ICredited | IVoided;

export type IncomeRules = IIncomeRules;

export type Instalment = IInstalment;

export type InvoiceDetail = IInvoiceDetail;

export type InvoiceEntry = IInvoiceEntry;

export type InvoiceRequest = IInvoiceRequest;

export type IssuedAs = IIssuedAs;

export type Line = ILine;

export type LineTax = ILineTax;

export type Method = ICash | IAccrual;

export type MethodChangeRule = IMethodChangeRule;

export type MonthTotal = IMonthTotal;

export type NewInvoice = INewInvoice;

export type PrepaymentRule = IPrepaymentRule;

export type Prepayments = "IncludeOnReceipt" | "DeferToNextYear";

export type Problem = IProblem;

export type RatePeriod = IRatePeriod;

export type Reason = "Unreadable" | "NotFound" | "Conflict" | "Refused" | "Broken";

export type ReceiptsTest = IReceiptsTest;

export type Recorded = IRecorded;

export type ReissuedAs = IReissuedAs;

export type Report = IReport;

export type ReportLine = IReportLine;

export type RuleSet = IRuleSet;

export type SalesTaxRule = ISalesTaxRule;

export type Status = "NotSent" | "Unpaid" | "PartlyPaid" | "Overdue" | "Settled" | "Cancelled";

export type Summary = ISummary;

export type Switch = ISwitch;

export type Terms = ITerms;

export type TestResult = ITestResult;

export type Totals = ITotals;

export type Work = IWork;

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
