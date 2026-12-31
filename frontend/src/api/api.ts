import { createApi, fetchBaseQuery } from "@reduxjs/toolkit/query/react";
import type { CompanyEntry, CompanyId, Day, InvoiceDetail, InvoiceId, Report, RuleSet, YearInShort } from "./types";

type Method = "cash" | "accrual";

export const api = createApi({
  baseQuery: fetchBaseQuery({ baseUrl: `${window.location.origin}/api` }),
  tagTypes: ["Books"],
  endpoints: (build) => ({
    // eslint-disable-next-line @typescript-eslint/no-invalid-void-type -- how the library spells "no argument"
    companies: build.query<CompanyEntry[], void>({ query: () => "companies" }),
    report: build.query<Report, { company: CompanyId; year: number; asOf: Day | undefined }>({
      query: ({ company, year, asOf }) => ({
        url: `companies/${company}/reports/${year}`,
        params: asOf ? { asOf: `${asOf}T23:59:59Z` } : {},
      }),
      providesTags: ["Books"],
    }),
    overview: build.query<YearInShort[], { company: CompanyId; asIfAlways?: Method }>({
      query: ({ company, asIfAlways }) => ({
        url: `companies/${company}/overview`,
        params: asIfAlways ? { asIfAlways } : {},
      }),
      providesTags: ["Books"],
    }),
    invoice: build.query<InvoiceDetail, InvoiceId>({ query: (id) => `invoices/${id}`, providesTags: ["Books"] }),
    rules: build.query<RuleSet[], string>({ query: (jurisdiction) => `rules/${jurisdiction}` }),
  }),
});

export const { useCompaniesQuery, useReportQuery, useOverviewQuery, useInvoiceQuery, useRulesQuery } = api;
