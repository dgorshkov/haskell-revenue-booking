import { Navigate, Route, Routes, useParams } from "react-router";
import { useCompaniesQuery } from "./api/api";
import { InvoicePage } from "./invoice/InvoicePage";
import { RevenuePage } from "./revenue/RevenuePage";
import { Loading, Trouble } from "./ui";

export function App() {
  return (
    <Routes>
      <Route path="/" element={<FirstCompany />} />
      <Route path="/companies/:company/revenue/:year" element={<RevenueRoute />} />
      <Route path="/invoices/:invoice" element={<InvoiceRoute />} />
      <Route path="*" element={<NothingHere />} />
    </Routes>
  );
}

/** The last finished year says more than one that has just begun. */
function FirstCompany() {
  const companies = useCompaniesQuery();
  const first = companies.data?.[0];
  if (companies.error) return <Trouble error={companies.error} retry={companies.refetch} />;
  if (companies.isLoading) return <Loading />;
  if (!first) return <main className="page">There are no companies yet.</main>;
  const year = Math.max(first.company.startedIn, new Date().getUTCFullYear() - 1);
  return <Navigate replace to={`/companies/${first.id}/revenue/${year}`} />;
}

function RevenueRoute() {
  const { company, year } = useParams();
  const key = wholeNumber(company);
  const chosen = wholeNumber(year);
  return key === undefined || chosen === undefined ? <NothingHere /> : <RevenuePage id={key} year={chosen} />;
}

function InvoiceRoute() {
  const id = wholeNumber(useParams().invoice);
  return id === undefined ? <NothingHere /> : <InvoicePage id={id} />;
}

function NothingHere() {
  return (
    <main className="page">
      <p>There is nothing at this address.</p>
    </main>
  );
}

const wholeNumber = (text: string | undefined) => (text && /^\d+$/.test(text) ? Number(text) : undefined);
