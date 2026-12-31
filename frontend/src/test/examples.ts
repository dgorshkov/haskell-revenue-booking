import type {
  Company,
  CompanyEntry,
  Decision,
  InvoiceDetail,
  Report,
  RuleSet,
  YearInShort,
} from "../api/types";

const citation = { label: "Rev. Proc. 2024-40", url: "https://example.test/limit" };

const company: Company = {
  name: "Quickstep Systems",
  about: "Wants the cash method, but outgrows the limit.",
  jurisdiction: "US",
  kind: "Corporation",
  startedIn: 2023,
  wants: "CashBasis",
  prepayments: "DeferToNextYear",
};

export const companies: CompanyEntry[] = [
  { id: 1, company: { ...company, name: "Fernhill Design", about: "A small studio." } },
  { id: 3, company },
];

const cash: Decision = {
  wanted: "CashBasis",
  method: { type: "Cash" },
  test: { average: 2_000_000_000, limit: 3_000_000_000, overYears: [2023], passed: true, citation },
};

const forcedAccrual: Decision = {
  wanted: "CashBasis",
  method: { type: "Accrual", value: "DeferToNextYear" },
  test: { average: 3_250_000_000, limit: 3_100_000_000, overYears: [2023, 2024], passed: false, citation },
};

const months = (sales: number) =>
  Array.from({ length: 12 }, (_, index) => ({ month: index + 1, sales: index === 1 ? sales : 0 }));

export const report2025: Report = {
  year: 2025,
  decision: forcedAccrual,
  totals: { sales: 5_000_000, adjustment: 12_500_000, revenue: 17_500_000, salesTax: 330_000 },
  months: months(5_000_000),
  lines: [
    { invoice: 70, number: "2025-0004", customer: "Harbor Lights Hotel", on: "2025-02-10", amount: 5_000_000, cause: "WorkDone" },
  ],
  switch: { previously: { type: "Cash" }, total: 50_000_000, citation },
  instalments: [{ changedIn: 2025, part: 1, parts: 4, amount: 12_500_000 }],
  crossing: [
    {
      invoice: 61,
      number: "2024-0050",
      customer: "Fable Toys",
      issuedOn: "2024-12-20",
      price: 50_000_000,
      before: 0,
      here: 0,
      adjusted: 50_000_000,
      remaining: 0,
      awaiting: null,
    },
    {
      invoice: 71,
      number: "2025-0009",
      customer: "Inkwell Printing",
      issuedOn: "2025-10-01",
      price: 365_000,
      before: 0,
      here: 92_000,
      adjusted: 0,
      remaining: 273_000,
      awaiting: "AwaitingWork",
    },
  ],
};

export const report2024: Report = {
  ...report2025,
  year: 2024,
  decision: cash,
  totals: { sales: 4_100_000, adjustment: 0, revenue: 4_100_000, salesTax: 0 },
  months: months(4_100_000),
  lines: [],
  switch: null,
  instalments: [],
  crossing: [],
};

const inShort = (year: number, decision: Decision, revenue: number): YearInShort => ({
  year,
  decision,
  totals: { sales: revenue, adjustment: 0, revenue, salesTax: 0 },
});

export const overviewCash = [inShort(2023, cash, 300_000), inShort(2024, cash, 400_000), inShort(2025, cash, 900_000)];
export const overviewAccrual = [inShort(2023, forcedAccrual, 350_000), inShort(2024, forcedAccrual, 800_000), inShort(2025, forcedAccrual, 450_000)];
export const overview = [inShort(2023, cash, 300_000), inShort(2024, cash, 400_000), inShort(2025, forcedAccrual, 450_000)];

export const rules2025: RuleSet = {
  jurisdiction: "US",
  year: 2025,
  currency: "USD",
  changes: [
    { title: "Cash method limit: $30M to $31M", detail: "Average yearly receipts over three years.", citation },
    { title: "Maryland: cloud software 0% to 3%", detail: "From July 1.", citation: { label: "Bulletin 56", url: "https://example.test/md" } },
  ],
  income: {
    accrual: { citation },
    cashMethod: {},
    prepayments: { mayDefer: true, citation },
    methodChange: { increaseOverYears: 4, decreaseOverYears: 1, citation },
  },
  salesTax: [],
};

export const invoice70: InvoiceDetail = {
  id: 70,
  company: 3,
  version: 3,
  summary: {
    status: "Settled",
    number: "2025-0004",
    customer: "Harbor Lights Hotel",
    issuedOn: "2025-02-01",
    dueOn: "2025-03-03",
    net: 5_000_000,
    tax: 330_000,
    gross: 5_330_000,
    outstanding: 0,
    editWaiting: false,
  },
  terms: {
    customer: { name: "Harbor Lights Hotel", region: "WA" },
    work: { from: "2025-02-10", to: "2025-02-10" },
    lines: [{ description: "Website design", category: "itServices", net: 5_000_000 }],
    paymentDays: 30,
  },
  draft: null,
  taxes: [{ basisPoints: 660, amount: 330_000, decidedOn: "2025-02-10", citation }],
  payments: [{ on: "2025-03-01", amount: 5_330_000 }],
  credits: [],
  activity: [
    { on: "2025-02-01", recordedAt: "2025-02-01T00:00:00Z", what: "DraftSaved", amount: null, note: null },
    { on: "2025-02-01", recordedAt: "2025-02-01T00:00:00Z", what: "Sent", amount: null, note: null },
    { on: "2025-03-01", recordedAt: "2025-03-01T00:00:00Z", what: "Paid", amount: 5_330_000, note: null },
  ],
};

/** Everything the revenue page of company 3 asks for. */
export const answers: Record<string, unknown> = {
  "/companies": companies,
  "/rules/US": [{ ...rules2025, year: 2024, changes: [] }, rules2025],
  ...Object.fromEntries<unknown>(
    [1, 3].flatMap((id): [string, unknown][] => [
      [`/companies/${id}/overview`, overview],
      [`/companies/${id}/overview?asIfAlways=cash`, overviewCash],
      [`/companies/${id}/overview?asIfAlways=accrual`, overviewAccrual],
      [`/companies/${id}/reports/2025`, report2025],
      [`/companies/${id}/reports/2024`, report2024],
    ]),
  ),
  "/invoices/70": invoice70,
};
