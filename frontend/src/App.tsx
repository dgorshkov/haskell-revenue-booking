import type { ReactNode } from "react";
import { Navigate, Route, Routes, useParams } from "react-router";
import { Title } from "@mantine/core";
import { revenueOf, wholeNumber } from "./address";
import { useCompaniesQuery } from "./api/api";
import type { CompanyId } from "./api/types";
import { InvoicePage } from "./invoice/InvoicePage";
import { InvoicesPage } from "./invoice/InvoicesPage";
import { NewInvoicePage } from "./invoice/NewInvoicePage";
import { InCurrencyOf } from "./money";
import { RevenuePage } from "./revenue/RevenuePage";
import { RulesPage } from "./rules/RulesPage";
import { Shell } from "./Shell";
import { useTitle } from "./title";
import { Loading, Trouble } from "./ui";

export function App() {
  return (
    <Routes>
      <Route element={<Shell />}>
        <Route path="/" element={<FirstCompany />} />
        <Route path="/companies/:company/revenue/:year" element={<YearRoute show={(id, year) => <RevenuePage id={id} year={year} />} />} />
        <Route path="/companies/:company/rules/:year" element={<YearRoute show={(id, year) => <RulesPage id={id} year={year} />} />} />
        <Route path="/companies/:company/invoices" element={<CompanyRoute show={(id) => <InvoicesPage id={id} />} />} />
        <Route path="/companies/:company/invoices/new" element={<CompanyRoute show={(id) => <NewInvoicePage id={id} />} />} />
        <Route path="/invoices/:invoice" element={<InvoiceRoute />} />
        <Route path="*" element={<NothingHere />} />
      </Route>
    </Routes>
  );
}

function FirstCompany() {
  const companies = useCompaniesQuery();
  const first = companies.data?.[0];
  if (companies.error) return <Trouble error={companies.error} retry={companies.refetch} />;
  if (companies.isLoading) return <Loading />;
  return first ? <Navigate replace to={revenueOf(first)} /> : <p>There are no companies yet.</p>;
}

function YearRoute({ show }: { show: (id: CompanyId, year: number) => ReactNode }) {
  const { company, year } = useParams();
  const id = wholeNumber(company);
  const chosen = wholeNumber(year);
  return id === undefined || chosen === undefined ? <NothingHere /> : <InCurrencyOf companyId={id}>{show(id, chosen)}</InCurrencyOf>;
}

function CompanyRoute({ show }: { show: (id: CompanyId) => ReactNode }) {
  const id = wholeNumber(useParams().company);
  return id === undefined ? <NothingHere /> : <InCurrencyOf companyId={id}>{show(id)}</InCurrencyOf>;
}

function InvoiceRoute() {
  const id = wholeNumber(useParams().invoice);
  return id === undefined ? <NothingHere /> : <InvoicePage key={id} id={id} />;
}

function NothingHere() {
  useTitle("Nothing here");
  return (
    <>
      <Title>Nothing here</Title>
      <p>There is nothing at this address.</p>
    </>
  );
}
