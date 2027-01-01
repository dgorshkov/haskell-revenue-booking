import { useRef, type RefObject } from "react";
import { Link } from "react-router";
import { useCompaniesQuery, useInvoiceQuery, useRulesQuery } from "../api/api";
import type { ByMethod, CompanyId, InvoiceDetail, InvoiceId, Jurisdiction, Spread, Status, Terms, Line, LineTax } from "../api/types";
import { date, percent } from "../format";
import { InCurrencyOf, useMoney } from "../money";
import { Top } from "../Top";
import { Loading, Section, Source, Trouble } from "../ui";
import { Actions } from "./Actions";
import { activities, statuses } from "./words";

export function InvoicePage({ id }: { id: InvoiceId }) {
  const { data: invoice, error, refetch } = useInvoiceQuery(id);
  const company = useCompaniesQuery().data?.find((entry) => entry.id === invoice?.company)?.company;
  const heading = useRef<HTMLHeadingElement>(null);
  return (
    <InCurrencyOf company={invoice?.company}>
      <Top title={invoice ? nameOf(invoice) : "Invoice"} company={invoice?.company} pageOf={(next) => `/companies/${next.id}/invoices`} />
      <main className="page">
        {error ? (
          <Trouble error={error} retry={refetch} />
        ) : invoice ? (
          <>
            <Heading invoice={invoice} title={heading} />
            {company && <Actions invoice={invoice} jurisdiction={company.jurisdiction} onSaved={() => heading.current?.focus()} />}
            <WhatWasSold invoice={invoice} />
            {company && <WhereItCounts counts={invoice.counts} status={invoice.summary.status} company={invoice.company} jurisdiction={company.jurisdiction} />}
            <WhatHappened invoice={invoice} />
          </>
        ) : (
          <Loading />
        )}
      </main>
    </InCurrencyOf>
  );
}

const nameOf = ({ summary }: InvoiceDetail) => (summary.number ? `Invoice ${summary.number}` : "Draft invoice");

function Heading({ invoice, title }: { invoice: InvoiceDetail; title: RefObject<HTMLHeadingElement | null> }) {
  const { summary, terms, draft } = invoice;
  const { exact } = useMoney();
  return (
    <>
      <h1 ref={title} tabIndex={-1}>{nameOf(invoice)}</h1>
      <p className="about">
        {terms.customer.name}, {terms.customer.region} · {statuses[summary.status]}
        {summary.issuedOn && ` · Issued ${date(summary.issuedOn)}`}
        {summary.dueOn && ` · Due ${date(summary.dueOn)}`}
      </p>
      {draft && (
        <p className="notice">
          The customer has not received this change yet: {exact(priceOf(draft))} without tax, in place of {exact(summary.net)}.
        </p>
      )}
    </>
  );
}

const priceOf = (terms: Terms) => terms.lines.reduce((total, line) => total + line.net, 0);

function WhatWasSold({ invoice: { summary, terms, taxes } }: { invoice: InvoiceDetail }) {
  const { exact } = useMoney();
  const isDraft = summary.number === null;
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
              <th scope="col" className="tax">Tax</th>
              <th scope="col" className="number">Rate</th>
              <th scope="col" className="number">Amount</th>
              <th scope="col">Rule</th>
            </tr>
          </thead>
          <tbody>
            {terms.lines.map((line, index) => (
              <LineRows key={index} line={line} taxes={taxes[index] ?? []} />
            ))}
          </tbody>
          <tfoot>
            <tr>
              <th scope="row">Total</th>
              <td className="number">{exact(summary.net)}</td>
              {isDraft ? (
                <td colSpan={4} />
              ) : (
                <>
                  <td colSpan={2} />
                  <td className="number">{exact(summary.tax)}</td>
                  <td />
                </>
              )}
            </tr>
          </tfoot>
        </table>
      </div>
      <p>
        {isDraft
          ? `Without tax: ${exact(summary.net)}. Tax is added when the invoice is issued.`
          : `With tax: ${exact(summary.gross)}. Left to settle: ${exact(summary.outstanding)}.`}
      </p>
    </Section>
  );
}

/** One row for each tax. The line itself is only named in the first. */
function LineRows({ line, taxes: [first, ...others] }: { line: Line; taxes: LineTax[] }) {
  const { exact } = useMoney();
  const rows = others.length + 1;
  return (
    <>
      <tr>
        <td rowSpan={rows}>{line.description}</td>
        <td rowSpan={rows} className="number">{exact(line.net)}</td>
        {first ? <TaxCells tax={first} /> : <td colSpan={4}>Decided when it is issued</td>}
      </tr>
      {others.map((tax) => (
        <tr key={tax.name}>
          <TaxCells tax={tax} />
        </tr>
      ))}
    </>
  );
}

function TaxCells({ tax }: { tax: LineTax }) {
  const { exact } = useMoney();
  return (
    <>
      <td className="tax">{tax.name}</td>
      <td className="number">{percent(tax.basisPoints)}</td>
      <td className="number">{exact(tax.amount)}</td>
      <td>
        <Source citation={tax.citation} />
      </td>
    </>
  );
}

function WhereItCounts({ counts, status, company, jurisdiction }: { counts: ByMethod | null; status: Status; company: CompanyId; jurisdiction: Jurisdiction }) {
  const covered = useRulesQuery(jurisdiction).data?.map((rules) => rules.year) ?? [];
  return (
    <Section title="Where it counts">
      {counts ? (
        <table className="counts">
          <tbody>
            <Counted name="Cash" spread={counts.cash} company={company} covered={covered} />
            <Counted name="Accrual" spread={counts.accrual} company={company} covered={covered} />
          </tbody>
        </table>
      ) : (
        <p>Nowhere. {status === "Cancelled" ? "This invoice is void." : "Only issued invoices count."}</p>
      )}
    </Section>
  );
}

/** There is only a report to go to for the years covered by rules. */
function Counted({ name, spread, company, covered }: { name: string; spread: Spread; company: CompanyId; covered: number[] }) {
  const { exact } = useMoney();
  return (
    <tr>
      <th scope="row">{name}</th>
      <td>
        {spread.years.map(({ year, amount }) => (
          <div key={year}>
            {exact(amount)} in {covered.includes(year) ? <Link to={`/companies/${company}/revenue/${year}`}>{year}</Link> : year}
          </div>
        ))}
        {spread.waiting !== 0 && <div>{exact(spread.waiting)} when it is paid</div>}
        {spread.years.length === 0 && spread.waiting === 0 && "Nothing is left to count."}
      </td>
    </tr>
  );
}

function WhatHappened({ invoice: { activity } }: { invoice: InvoiceDetail }) {
  const { exact } = useMoney();
  return (
    <Section title="What happened">
      <ol className="activity">
        {activity.map((entry, index) => (
          <li key={index}>
            <time dateTime={entry.on}>{date(entry.on)}</time>
            <span>{activities[entry.what]}</span>
            <span className="number">{entry.amount === null ? "" : exact(entry.amount)}</span>
            <span className="quiet">{entry.note}</span>
          </li>
        ))}
      </ol>
    </Section>
  );
}
