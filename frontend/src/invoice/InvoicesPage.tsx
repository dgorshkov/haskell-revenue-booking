import { useState } from "react";
import { Link, useSearchParams } from "react-router";
import { useCompaniesQuery, useInvoicesQuery } from "../api/api";
import type { CompanyId, InvoiceEntry, Status } from "../api/types";
import { date, yearOf } from "../format";
import { useMoney } from "../money";
import { Top } from "../Top";
import { Field, Loading, Trouble } from "../ui";
import { GenerateYear } from "./GenerateYear";
import { statuses } from "./words";

const pageSize = 50;

export function InvoicesPage({ id }: { id: CompanyId }) {
  const company = useCompaniesQuery().data?.find((entry) => entry.id === id)?.company;
  const invoices = useInvoicesQuery(id);
  return (
    <>
      <Top title="Invoices" company={id} pageOf={(next) => `/companies/${next.id}/invoices`} />
      <main className="page">
        <div className="title">
          <h1>Invoices</h1>
          <Link className="button main" to={`/companies/${id}/invoices/new`}>
            New invoice
          </Link>
        </div>
        {company && <GenerateYear key={id} id={id} startedIn={company.startedIn} />}
        {invoices.error ? (
          <Trouble error={invoices.error} retry={invoices.refetch} />
        ) : invoices.currentData ? (
          <InvoiceList invoices={invoices.currentData} />
        ) : (
          <Loading />
        )}
      </main>
    </>
  );
}

function InvoiceList({ invoices }: { invoices: InvoiceEntry[] }) {
  const [search, setSearch] = useSearchParams();
  const size = Math.max(pageSize, Number(search.get("rows")) || 0);
  const year = search.get("year") ?? "";
  const status = search.get("status") ?? "";
  const text = search.get("text") ?? "";
  const filter = (name: string, value: string) => {
    setSearch(
      (now) => {
        if (value) now.set(name, value);
        else now.delete(name);
        if (name !== "rows") now.delete("rows");
        return now;
      },
      { replace: true },
    );
  };

  const years = [...new Set(invoices.flatMap(({ summary }) => (summary.issuedOn ? [yearOf(summary.issuedOn)] : [])))];
  const matching = invoices
    .filter(({ summary }) => !year || summary.issuedOn?.startsWith(year))
    .filter(({ summary }) => !status || summary.status === status)
    .filter(({ summary }) => `${summary.customer} ${summary.number ?? "draft"}`.toLowerCase().includes(text.toLowerCase()))
    .sort(draftsThenNewest);

  return (
    <section className="section" aria-label="Invoices">
      <div className="fields">
        <Field label="Year">
          <select value={year} onChange={(event) => { filter("year", event.target.value); }}>
            <option value="">All years</option>
            {years.sort((a, b) => b - a).map((option) => (
              <option key={option}>{option}</option>
            ))}
          </select>
        </Field>
        <Field label="Status">
          <select value={status} onChange={(event) => { filter("status", event.target.value); }}>
            <option value="">Any status</option>
            {(Object.keys(statuses) as Status[]).map((option) => (
              <option key={option} value={option}>
                {statuses[option]}
              </option>
            ))}
          </select>
        </Field>
        <Field label="Customer or number">
          <SearchBox text={text} change={(next) => { filter("text", next); }} />
        </Field>
      </div>
      {matching.length === 0 ? (
        <p>No invoice matches.</p>
      ) : (
        <>
          <p className="quiet" role="status">
            {matching.length === 1 ? "1 invoice" : `${matching.length} invoices`}
          </p>
          <InvoiceTable invoices={matching.slice(0, size)} />
          {matching.length > size && (
            <button type="button" className="more" onClick={() => { filter("rows", String(size + pageSize)); }}>
              Show more
            </button>
          )}
        </>
      )}
    </section>
  );
}

/**
 * The address follows a moment later than the keys. So while somebody types, the box shows what
 * was typed, and only after that what the address says.
 */
function SearchBox({ text, change }: { text: string; change: (text: string) => void }) {
  const [typed, setTyped] = useState<string>();
  return (
    <input
      type="search"
      value={typed ?? text}
      onChange={(event) => {
        setTyped(event.target.value);
        change(event.target.value);
      }}
      onBlur={() => { setTyped(undefined); }}
    />
  );
}

function InvoiceTable({ invoices }: { invoices: InvoiceEntry[] }) {
  const { exact } = useMoney();
  return (
    <div className="scroll">
      <table>
        <thead>
          <tr>
            <th scope="col">Invoice</th>
            <th scope="col">Customer</th>
            <th scope="col">Issued</th>
            <th scope="col">Due</th>
            <th scope="col" className="number">Total with tax</th>
            <th scope="col" className="number">Left to settle</th>
            <th scope="col">Status</th>
          </tr>
        </thead>
        <tbody>
          {invoices.map(({ id, summary }) => (
            <tr key={id}>
              <td><Link to={`/invoices/${id}`}>{summary.number ?? "Draft"}</Link></td>
              <td>{summary.customer}</td>
              <td>{summary.issuedOn ? date(summary.issuedOn) : "–"}</td>
              <td>{summary.dueOn ? date(summary.dueOn) : "–"}</td>
              <td className="number">{summary.number === null ? `${exact(summary.net)} + tax` : exact(summary.gross)}</td>
              <td className="number">{summary.number === null || summary.outstanding === 0 ? "–" : exact(summary.outstanding)}</td>
              <td>
                {statuses[summary.status]}
                {summary.editWaiting && ", change waiting"}
              </td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

const lastDay = "9999-12-31";
const draftsThenNewest = (a: InvoiceEntry, b: InvoiceEntry) =>
  (b.summary.issuedOn ?? lastDay).localeCompare(a.summary.issuedOn ?? lastDay) || b.id - a.id;
