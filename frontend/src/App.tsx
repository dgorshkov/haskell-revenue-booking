import type { ReactNode } from "react";
import { Navigate, Route, Routes, useParams } from "react-router";
import { useCompaniesQuery } from "./api/api";
import type { CompanyId } from "./api/types";
import { InvoicePage } from "./invoice/InvoicePage";
import { NewInvoicePage } from "./invoice/NewInvoicePage";
import { InvoicesPage } from "./invoice/InvoicesPage";
import { InCurrencyOf } from "./money";
import { RevenuePage } from "./revenue/RevenuePage";
import { RulesPage } from "./rules/RulesPage";
import { firstYearToShow, useTitle } from "./Top";
import { Loading, Trouble } from "./ui";

export function App() {
  return (
    <Routes>
      <Route path="/" element={<FirstCompany />} />
      <Route path="/companies/:company/revenue/:year" element={<YearRoute show={(id, year) => <RevenuePage id={id} year={year} />} />} />
      <Route path="/companies/:company/rules/:year" element={<YearRoute show={(id, year) => <RulesPage id={id} year={year} />} />} />
      <Route path="/companies/:company/invoices" element={<CompanyRoute show={(id) => <InvoicesPage id={id} />} />} />
      <Route path="/companies/:company/invoices/new" element={<CompanyRoute show={(id) => <NewInvoicePage id={id} />} />} />
      <Route path="/invoices/:invoice" element={<InvoiceRoute />} />
      <Route path="*" element={<NothingHere />} />
    </Routes>
  );
}

function FirstCompany() {
  const companies = useCompaniesQuery();
  const first = companies.data?.[0];
  if (companies.error) return <Trouble error={companies.error} retry={companies.refetch} />;
  if (companies.isLoading) return <Loading />;
  if (!first) return <main className="page">There are no companies yet.</main>;
  return <Navigate replace to={`/companies/${first.id}/revenue/${firstYearToShow(first.company)}`} />;
}

function YearRoute({ show }: { show: (id: CompanyId, year: number) => ReactNode }) {
  const { company, year } = useParams();
  const id = wholeNumber(company);
  const chosen = wholeNumber(year);
  return id === undefined || chosen === undefined ? <NothingHere /> : <InCurrencyOf company={id}>{show(id, chosen)}</InCurrencyOf>;
}

function CompanyRoute({ show }: { show: (id: CompanyId) => ReactNode }) {
  const id = wholeNumber(useParams().company);
  return id === undefined ? <NothingHere /> : <InCurrencyOf company={id}>{show(id)}</InCurrencyOf>;
}

function InvoiceRoute() {
  const id = wholeNumber(useParams().invoice);
  return id === undefined ? <NothingHere /> : <InvoicePage key={id} id={id} />;
}

function NothingHere() {
  useTitle("Nothing here");
  return (
    <main className="page">
      <h1>Nothing here</h1>
      <p>There is nothing at this address.</p>
    </main>
  );
}

const wholeNumber = (text: string | undefined) => (text && /^\d+$/.test(text) ? Number(text) : undefined);
