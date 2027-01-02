import { createApi, fetchBaseQuery } from "@reduxjs/toolkit/query/react";
import type {
  CompanyDetail,
  CompanyId,
  CreateInvoiceRequest,
  Day,
  DiscardEditRequest,
  InvoiceDetail,
  InvoiceId,
  InvoiceListItem,
  IssueCreditNoteRequest,
  IssueRequest,
  RecordPaymentRequest,
  Report,
  RuleSet,
  SalesTaxByRule,
  SampleYearRequest,
  SampleYearResult,
  SaveContentRequest,
  VoidInvoiceRequest,
  YearOverview,
} from "./types";
import { endOf } from "../format";

interface To<Body> {
  id: InvoiceId;
  body: Body;
}

interface For<Body> {
  companyId: CompanyId;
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
      companies: build.query<CompanyDetail[], void>({ query: () => "companies" }),
      rules: build.query<RuleSet[], string>({ query: (jurisdiction) => `rules/${jurisdiction}` }),
      report: build.query<Report, { companyId: CompanyId; year: number; asOf: Day | undefined }>({
        query: ({ companyId, year, asOf }) => ({
          url: `companies/${companyId}/reports/${year}`,
          params: asOf ? { asOf: endOf(asOf) } : {},
        }),
        providesTags: ["Books"],
      }),
      overview: build.query<YearOverview[], { companyId: CompanyId; asIfAlways?: "cash" | "accrual" }>({
        query: ({ companyId, asIfAlways }) => ({
          url: `companies/${companyId}/overview`,
          params: asIfAlways ? { asIfAlways } : {},
        }),
        providesTags: ["Books"],
      }),
      salesTax: build.query<SalesTaxByRule[], { companyId: CompanyId; year: number }>({
        query: ({ companyId, year }) => `companies/${companyId}/sales-tax/${year}`,
        providesTags: ["Books"],
      }),
      invoices: build.query<InvoiceListItem[], CompanyId>({
        query: (companyId) => `companies/${companyId}/invoices`,
        providesTags: ["Books"],
      }),
      invoice: build.query<InvoiceDetail, InvoiceId>({ query: (id) => `invoices/${id}`, providesTags: ["Books"] }),
      createInvoice: build.mutation<InvoiceDetail, For<CreateInvoiceRequest>>({
        query: ({ companyId, body }) => ({ url: `companies/${companyId}/invoices`, method: "POST", body }),
        invalidatesTags: ["Books"],
      }),
      addSampleYear: build.mutation<SampleYearResult, For<SampleYearRequest>>({
        query: ({ companyId, body }) => ({ url: `companies/${companyId}/sample-years`, method: "POST", body }),
        invalidatesTags: ["Books"],
      }),
      saveContent: change<SaveContentRequest>("content", "PUT"),
      issue: change<IssueRequest>("issue"),
      discardEdit: change<DiscardEditRequest>("discard-edit"),
      recordPayment: change<RecordPaymentRequest>("payments"),
      issueCreditNote: change<IssueCreditNoteRequest>("credit-notes"),
      voidInvoice: change<VoidInvoiceRequest>("void"),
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
  useSaveContentMutation,
  useIssueMutation,
  useDiscardEditMutation,
  useRecordPaymentMutation,
  useIssueCreditNoteMutation,
  useVoidInvoiceMutation,
} = api;
