import { Link } from "react-router";
import { useCompaniesQuery, useInvoiceQuery } from "../api/api";
import type { ByMethod, CompanyId, InvoiceDetail, InvoiceId, Spread, Terms } from "../api/types";
import { cents, date, percent } from "../format";
import { Top } from "../Top";
import { Loading, Section, Source, Trouble } from "../ui";
import { Actions } from "./Actions";
import { activities, statuses } from "./words";

export function InvoicePage({ id }: { id: InvoiceId }) {
  const { data: invoice, error, refetch } = useInvoiceQuery(id);
  const company = useCompaniesQuery().data?.find((entry) => entry.id === invoice?.company)?.company;
  return (
    <>
      <Top company={invoice?.company} pageOf={(next) => `/companies/${next.id}/invoices`} />
      <main className="page">
        {error ? (
          <Trouble error={error} retry={refetch} />
        ) : invoice ? (
          <>
            <Heading invoice={invoice} />
            {company && <Actions invoice={invoice} jurisdiction={company.jurisdiction} />}
            <WhatWasSold invoice={invoice} />
            <WhereItCounts counts={invoice.counts} company={invoice.company} />
            <WhatHappened invoice={invoice} />
          </>
        ) : (
          <Loading />
        )}
      </main>
    </>
  );
}

function Heading({ invoice: { summary, terms, draft } }: { invoice: InvoiceDetail }) {
  return (
    <>
      <h1>{summary.number ? `Invoice ${summary.number}` : "Draft invoice"}</h1>
      <p className="about">
        {terms.customer.name}, {terms.customer.region} · {statuses[summary.status]}
        {summary.issuedOn && ` · Issued ${date(summary.issuedOn)}`}
        {summary.dueOn && ` · Due ${date(summary.dueOn)}`}
      </p>
      {draft && (
        <p className="notice">
          The customer has not received this change yet: {cents(priceOf(draft))} without tax, in place of {cents(summary.net)}.
        </p>
      )}
    </>
  );
}

const priceOf = (terms: Terms) => terms.lines.reduce((total, line) => total + line.net, 0);

function WhatWasSold({ invoice: { summary, terms, taxes } }: { invoice: InvoiceDetail }) {
  return (
    <Section title="What was sold">
      <p className="quiet">
        {terms.work.from === terms.work.to
          ? `Work on ${date(terms.work.from)}`
          : `Work from ${date(terms.work.from)} to ${date(terms.work.to)}`}
      </p>
      <div className="scroll">
        <table>
          <thead>
            <tr>
              <th scope="col">Description</th>
              <th scope="col" className="number">Price</th>
              <th scope="col" className="number">Tax rate</th>
              <th scope="col" className="number">Sales tax</th>
              <th scope="col">Rule</th>
            </tr>
          </thead>
          <tbody>
            {terms.lines.map((line, index) => {
              const tax = taxes[index];
              return (
                <tr key={index}>
                  <td>{line.description}</td>
                  <td className="number">{cents(line.net)}</td>
                  <td className="number">{tax ? percent(tax.basisPoints) : "–"}</td>
                  <td className="number">{tax ? cents(tax.amount) : "–"}</td>
                  <td>{tax ? <Source citation={tax.citation} /> : "Decided when it is issued"}</td>
                </tr>
              );
            })}
          </tbody>
          <tfoot>
            <tr>
              <th scope="row">Total</th>
              <td className="number">{cents(summary.net)}</td>
              <td />
              <td className="number">{cents(summary.tax)}</td>
              <td />
            </tr>
          </tfoot>
        </table>
      </div>
      <p>
        With tax: {cents(summary.gross)}. Left to settle: {cents(summary.outstanding)}.
      </p>
    </Section>
  );
}

function WhereItCounts({ counts, company }: { counts: ByMethod | null; company: CompanyId }) {
  return (
    <Section title="Where it counts">
      {counts ? (
        <table className="counts">
          <tbody>
            <Counted name="Cash" spread={counts.cash} company={company} />
            <Counted name="Accrual" spread={counts.accrual} company={company} />
          </tbody>
        </table>
      ) : (
        <p>Nowhere. Only issued invoices count.</p>
      )}
    </Section>
  );
}

function Counted({ name, spread, company }: { name: string; spread: Spread; company: CompanyId }) {
  return (
    <tr>
      <th scope="row">{name}</th>
      <td>
        {spread.years.map(({ year, amount }) => (
          <div key={year}>
            {cents(amount)} in <Link to={`/companies/${company}/revenue/${year}`}>{year}</Link>
          </div>
        ))}
        {spread.waiting !== 0 && <div>{cents(spread.waiting)} when it is paid</div>}
        {spread.years.length === 0 && spread.waiting === 0 && "Nothing is left to count."}
      </td>
    </tr>
  );
}

function WhatHappened({ invoice: { activity } }: { invoice: InvoiceDetail }) {
  return (
    <Section title="What happened">
      <ol className="activity">
        {activity.map((entry, index) => (
          <li key={index}>
            <time dateTime={entry.on}>{date(entry.on)}</time>
            <span>{activities[entry.what]}</span>
            <span className="number">{entry.amount === null ? "" : cents(entry.amount)}</span>
            <span className="quiet">{entry.note}</span>
          </li>
        ))}
      </ol>
    </Section>
  );
}
