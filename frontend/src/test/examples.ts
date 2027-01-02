import type {
  CashAccess,
  Company,
  CompanyDetail,
  MethodDecision,
  InvoiceDetail,
  InvoiceListItem,
  Report,
  RuleSet,
  SalesTaxByRule,
  SalesTaxRule,
  YearOverview,
} from "../api/types";

const citation = { label: "Rev. Proc. 2024-40", url: "https://example.test/limit" };

const company: Company = {
  name: "Quickstep Systems",
  about: "Wants the cash method, but outgrows the limit.",
  jurisdiction: "US",
  kind: "Corporation",
  startedIn: 2023,
  wants: "CashBasis",
  prepayments: "Defer",
};

export const companies: CompanyDetail[] = [
  { id: 1, currency: "USD", company: { ...company, name: "Fernhill Design", about: "A small studio." } },
  { id: 3, currency: "USD", company },
  { id: 4, currency: "CAD", company: { ...company, name: "Tamarack Software", about: "Sells long plans.", jurisdiction: "CA" } },
];

const upTo = (limit: number): CashAccess => ({ type: "UpTo", value: { limit, averageOverYears: 3, citation } });

const cash: MethodDecision = {
  wanted: "CashBasis",
  method: { type: "Cash" },
  cashRule: upTo(3_000_000_000),
  receiptsTest: { average: 2_000_000_000, limit: 3_000_000_000, overYears: [2023], passed: true, citation },
};

const forcedAccrual: MethodDecision = {
  wanted: "CashBasis",
  method: { type: "Accrual", value: { dueCountsAsReceived: true, deferral: "UntilEndOfNextYear" } },
  cashRule: upTo(3_100_000_000),
  receiptsTest: { average: 3_250_000_000, limit: 3_100_000_000, overYears: [2023, 2024], passed: false, citation },
};

const months = (fromInvoices: number) =>
  Array.from({ length: 12 }, (_, index) => ({ month: index + 1, fromInvoices: index === 1 ? fromInvoices : 0 }));

export const report2025: Report = {
  year: 2025,
  decision: forcedAccrual,
  totals: { fromInvoices: 5_000_000, fromAdjustments: 12_500_000, revenue: 17_500_000, salesTax: 330_000 },
  months: months(5_000_000),
  entries: [
    { invoiceId: 70, number: "2025-0004", customer: "Harbor Lights Hotel", on: "2025-02-10", amount: 5_000_000, cause: "WorkDone" },
  ],
  methodChange: { previousMethod: { type: "Cash" }, adjustment: 50_000_000, citation },
  installments: [{ changedIn: 2025, part: 1, parts: 4, amount: 12_500_000, acceleratedBy: null }],
  crossYearInvoices: [
    {
      invoiceId: 61,
      number: "2024-0050",
      customer: "Fable Toys",
      issuedOn: "2024-12-20",
      netAfterCreditNotes: 50_000_000,
      recognizedBefore: 0,
      recognizedThisYear: 0,
      adjustedThisYear: 50_000_000,
      unrecognized: 0,
      awaiting: null,
    },
    {
      invoiceId: 71,
      number: "2025-0009",
      customer: "Inkwell Printing",
      issuedOn: "2025-10-01",
      netAfterCreditNotes: 365_000,
      recognizedBefore: 0,
      recognizedThisYear: 92_000,
      adjustedThisYear: 0,
      unrecognized: 273_000,
      awaiting: "AwaitingWork",
    },
  ],
};

export const report2024: Report = {
  ...report2025,
  year: 2024,
  decision: cash,
  totals: { fromInvoices: 4_100_000, fromAdjustments: 0, revenue: 4_100_000, salesTax: 0 },
  months: months(4_100_000),
  entries: [],
  methodChange: null,
  installments: [],
  crossYearInvoices: [],
};

/** The Canadian company wants cash, and its rules do not allow it. */
export const canadian2025: Report = {
  ...report2025,
  decision: {
    wanted: "CashBasis",
    method: { type: "Accrual", value: { dueCountsAsReceived: false, deferral: "UntilEarned" } },
    cashRule: { type: "Never", value: { citation: { label: "CRA: accounting methods", url: "https://example.test/cra" } } },
    receiptsTest: null,
  },
  methodChange: null,
  installments: [],
};

const yearOverview = (year: number, decision: MethodDecision, revenue: number): YearOverview => ({
  year,
  decision,
  totals: { fromInvoices: revenue, fromAdjustments: 0, revenue, salesTax: 0 },
});

export const overviewCash = [yearOverview(2023, cash, 300_000), yearOverview(2024, cash, 400_000), yearOverview(2025, cash, 900_000)];
export const overviewAccrual = [yearOverview(2023, forcedAccrual, 350_000), yearOverview(2024, forcedAccrual, 800_000), yearOverview(2025, forcedAccrual, 450_000)];
export const overview = [yearOverview(2023, cash, 300_000), yearOverview(2024, cash, 400_000), yearOverview(2025, forcedAccrual, 450_000)];

export const rules2025: RuleSet = {
  jurisdiction: "US",
  year: 2025,
  currency: "USD",
  changes: [
    { title: "Cash method limit: $30M to $31M", detail: "Average yearly receipts over three years.", citation },
    { title: "Maryland: cloud software 0% to 3%", detail: "From July 1.", citation: { label: "Bulletin 56", url: "https://example.test/md" } },
  ],
  income: {
    accrual: { dueCountsAsReceived: true, citation },
    cashMethod: {
      Corporation: upTo(3_100_000_000),
      Individual: { type: "Always", value: { citation } },
    },
    prepayments: { deferral: "UntilEndOfNextYear", citation },
    methodChange: { increaseOverYears: 4, decreaseOverYears: 1, citation, restDueOnReturnToCash: { label: "Rev. Proc. 2025-23", url: "https://example.test/rest" } },
  },
  salesTax: [
    { name: "Sales tax", region: "CA", regionName: "California", category: "software", categoryName: "Cloud software", decidedBy: "PaymentDue", rates: [], citation },
    { name: "Sales tax", region: "CA", regionName: "California", category: "itServices", categoryName: "IT services", decidedBy: "PaymentDue", rates: [], citation },
    { name: "Sales tax", region: "WA", regionName: "Washington", category: "software", categoryName: "Cloud software", decidedBy: "ServiceStart", rates: [], citation },
    { name: "Sales tax", region: "WA", regionName: "Washington", category: "itServices", categoryName: "IT services", decidedBy: "ServiceStart", rates: [], citation },
  ],
};

export const canadianRules2025: RuleSet = {
  ...rules2025,
  jurisdiction: "CA",
  currency: "CAD",
  changes: [],
  income: {
    accrual: { dueCountsAsReceived: false, citation },
    cashMethod: { Corporation: { type: "Never", value: { citation } }, Individual: { type: "Never", value: { citation } } },
    prepayments: { deferral: "UntilEarned", citation },
    methodChange: null,
  },
};

export const invoice70: InvoiceDetail = {
  id: 70,
  companyId: 3,
  version: 3,
  summary: {
    status: "Settled",
    number: "2025-0004",
    customer: "Harbor Lights Hotel",
    issuedOn: "2025-02-01",
    dueOn: "2025-03-03",
    netTotal: 5_000_000,
    salesTaxTotal: 330_000,
    grossTotal: 5_330_000,
    outstanding: 0,
    hasPendingEdit: false,
  },
  content: {
    customer: { name: "Harbor Lights Hotel", region: "WA" },
    work: { from: "2025-02-10", to: "2025-02-10" },
    lines: [{ description: "Website design", category: "itServices", net: 5_000_000 }],
    paymentDays: 30,
  },
  pendingEdit: null,
  taxes: [[{ name: "Sales tax", basisPoints: 660, amount: 330_000, decidedOn: "2025-02-10", citation }]],
  payments: [{ on: "2025-03-01", amount: 5_330_000 }],
  creditNotes: [],
  activity: [
    { on: "2025-02-01", recordedAt: "2025-02-01T00:00:00Z", kind: "DraftSaved", amount: null, note: null },
    { on: "2025-02-01", recordedAt: "2025-02-01T00:00:00Z", kind: "Issued", amount: null, note: null },
    { on: "2025-03-01", recordedAt: "2025-03-01T00:00:00Z", kind: "PaymentReceived", amount: 5_330_000, note: null },
  ],
  actions: ["Edit"],
  recognition: {
    cash: { years: [{ year: 2025, amount: 5_000_000 }], awaitingPayment: 0 },
    accrual: { years: [{ year: 2025, amount: 5_000_000 }], awaitingPayment: 0 },
  },
};

export const unpaid: InvoiceDetail = {
  ...invoice70,
  id: 71,
  version: 2,
  summary: {
    ...invoice70.summary,
    status: "Unpaid",
    number: "2025-0009",
    customer: "Inkwell Printing",
    issuedOn: "2025-12-20",
    dueOn: "2026-01-19",
    outstanding: 5_330_000,
  },
  payments: [],
  activity: invoice70.activity.slice(0, 2),
  actions: ["Edit", "RecordPayment", "IssueCreditNote", "VoidInvoice"],
  recognition: {
    cash: { years: [], awaitingPayment: 5_000_000 },
    accrual: { years: [{ year: 2025, amount: 3_000_000 }, { year: 2026, amount: 2_000_000 }], awaitingPayment: 0 },
  },
};

export const draft: InvoiceDetail = {
  ...unpaid,
  id: 72,
  version: 1,
  summary: { ...unpaid.summary, status: "Draft", number: null, customer: "Fable Toys", issuedOn: null, dueOn: null, salesTaxTotal: 0, grossTotal: 5_000_000, outstanding: 5_000_000 },
  taxes: [],
  activity: invoice70.activity.slice(0, 1),
  actions: ["Edit", "Issue"],
  recognition: null,
};

const listItem = ({ id, summary }: InvoiceDetail): InvoiceListItem => ({ id, summary });

const washington: SalesTaxRule = {
  name: "Sales tax",
  region: "WA",
  regionName: "Washington",
  category: "itServices",
  categoryName: "IT services",
  decidedBy: "ServiceStart",
  rates: [
    { from: "2025-01-01", to: "2025-09-30", basisPoints: 0 },
    { from: "2025-10-01", to: "2025-12-31", basisPoints: 650 },
  ],
  citation: { label: "ESSB 5814", url: "https://example.test/wa" },
};

export const salesTax2025: SalesTaxByRule[] = [
  {
    rule: washington,
    tax: 65_000,
    lineItems: [
      { invoiceId: 70, number: "2025-0004", customer: "Harbor Lights Hotel", decidedOn: "2025-02-10", net: 5_000_000, basisPoints: 0, tax: 0 },
      { invoiceId: 71, number: "2025-0009", customer: "Inkwell Printing", decidedOn: "2025-10-05", net: 1_000_000, basisPoints: 650, tax: 65_000 },
    ],
  },
  {
    rule: { ...washington, region: "CA", regionName: "California", decidedBy: "PaymentDue", rates: [{ from: "2025-01-01", to: "2025-12-31", basisPoints: 0 }] },
    tax: 0,
    lineItems: [],
  },
];

/** Everything the revenue page of company 3 asks for. */
export const answers: Record<string, unknown> = {
  "/companies": companies,
  "/rules/US": [{ ...rules2025, year: 2024, changes: [] }, rules2025],
  ...Object.fromEntries<unknown>(
    [1, 3, 4].flatMap((id): [string, unknown][] => [
      [`/companies/${id}/overview`, overview],
      [`/companies/${id}/overview?asIfAlways=cash`, overviewCash],
      [`/companies/${id}/overview?asIfAlways=accrual`, overviewAccrual],
      [`/companies/${id}/reports/2025`, report2025],
      [`/companies/${id}/reports/2024`, report2024],
    ]),
  ),
  "/companies/4/reports/2025": canadian2025,
  "/companies/4/invoices": [listItem({ ...invoice70, id: 80 })],
  "/companies/4/sales-tax/2025": salesTax2025,
  "/invoices/80": { ...invoice70, id: 80, companyId: 4 },
  "/rules/CA": [canadianRules2025],
  "/companies/3/invoices": [
    ...[2023, 2024].map((year, index): InvoiceListItem => ({
      id: index + 1,
      summary: { ...invoice70.summary, number: `${year}-0001`, customer: "Fable Toys", issuedOn: `${year}-05-01` },
    })),
    listItem(invoice70),
    listItem(unpaid),
    listItem(draft),
  ],
  "/companies/3/sales-tax/2025": salesTax2025,
  "/companies/3/sales-tax/2024": [],
  "/invoices/70": invoice70,
  "/invoices/71": unpaid,
  "/invoices/72": draft,
};
