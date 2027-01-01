import { createApi, fetchBaseQuery } from "@reduxjs/toolkit/query/react";
import type {
  CompanyEntry,
  CompanyId,
  CreateInvoiceRequest,
  CreditNoteRequest,
  Day,
  DiscardEditRequest,
  InvoiceDetail,
  InvoiceEntry,
  InvoiceId,
  IssueRequest,
  RecordPaymentRequest,
  Report,
  RuleSet,
  SalesTaxByRule,
  SampleYearRequest,
  SampleYearResult,
  SaveDraftRequest,
  VoidRequest,
  YearOverview,
} from "./types";
import { endOf } from "../format";

interface To<Body> {
  id: InvoiceId;
  body: Body;
}

interface For<Body> {
  company: CompanyId;
  body: Body;
}

export const api = createApi({
  baseQuery: fetchBaseQuery({ baseUrl: `${window.location.origin}/api` }),
  // Any change to an invoice can move money between years, so it refreshes
  // everything that comes from the books. So does a refusal, because it may mean
  // that somebody else has changed the invoice.
  tagTypes: ["Books"],
  endpoints: (build) => {
    const change = <Body>(what: string, method = "POST") =>
      build.mutation<InvoiceDetail, To<Body>>({
        query: ({ id, body }) => ({ url: `invoices/${id}/${what}`, method, body }),
        invalidatesTags: ["Books"],
      });

    return {
      // eslint-disable-next-line @typescript-eslint/no-invalid-void-type -- how the library spells "no argument"
      companies: build.query<CompanyEntry[], void>({ query: () => "companies" }),
      rules: build.query<RuleSet[], string>({ query: (jurisdiction) => `rules/${jurisdiction}` }),
      report: build.query<Report, { company: CompanyId; year: number; asOf: Day | undefined }>({
        query: ({ company, year, asOf }) => ({
          url: `companies/${company}/reports/${year}`,
          params: asOf ? { asOf: endOf(asOf) } : {},
        }),
        providesTags: ["Books"],
      }),
      overview: build.query<YearOverview[], { company: CompanyId; asIfAlways?: "cash" | "accrual" }>({
        query: ({ company, asIfAlways }) => ({
          url: `companies/${company}/overview`,
          params: asIfAlways ? { asIfAlways } : {},
        }),
        providesTags: ["Books"],
      }),
      salesTax: build.query<SalesTaxByRule[], { company: CompanyId; year: number }>({
        query: ({ company, year }) => `companies/${company}/sales-tax/${year}`,
        providesTags: ["Books"],
      }),
      invoices: build.query<InvoiceEntry[], CompanyId>({
        query: (company) => `companies/${company}/invoices`,
        providesTags: ["Books"],
      }),
      invoice: build.query<InvoiceDetail, InvoiceId>({ query: (id) => `invoices/${id}`, providesTags: ["Books"] }),
      createInvoice: build.mutation<InvoiceDetail, For<CreateInvoiceRequest>>({
        query: ({ company, body }) => ({ url: `companies/${company}/invoices`, method: "POST", body }),
        invalidatesTags: ["Books"],
      }),
      addSampleYear: build.mutation<SampleYearResult, For<SampleYearRequest>>({
        query: ({ company, body }) => ({ url: `companies/${company}/sample-years`, method: "POST", body }),
        invalidatesTags: ["Books"],
      }),
      saveDraft: change<SaveDraftRequest>("draft", "PUT"),
      issue: change<IssueRequest>("issue"),
      discardEdit: change<DiscardEditRequest>("discard"),
      recordPayment: change<RecordPaymentRequest>("payments"),
      issueCreditNote: change<CreditNoteRequest>("credit-notes"),
      voidInvoice: change<VoidRequest>("void"),
    };
  },
});

export const {
  useCompaniesQuery,
  useRulesQuery,
  useReportQuery,
  useOverviewQuery,
  useSalesTaxQuery,
  useInvoicesQuery,
  useInvoiceQuery,
  useCreateInvoiceMutation,
  useAddSampleYearMutation,
  useSaveDraftMutation,
  useIssueMutation,
  useDiscardEditMutation,
  useRecordPaymentMutation,
  useIssueCreditNoteMutation,
  useVoidInvoiceMutation,
} = api;
