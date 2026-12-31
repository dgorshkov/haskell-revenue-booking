import { useNavigate } from "react-router";
import { useInvoiceQuery } from "../api/api";
import type { InvoiceDetail, InvoiceId, Status, What } from "../api/types";
import { cents, date } from "../format";
import { Loading, Section, Trouble } from "../ui";

export const statuses: Record<Status, string> = {
  NotSent: "Draft",
  Unpaid: "Unpaid",
  PartlyPaid: "Partly paid",
  Overdue: "Overdue",
  Settled: "Settled",
  Cancelled: "Void",
};

const activities: Record<What, string> = {
  DraftSaved: "Draft saved",
  Sent: "Issued",
  ChangeSaved: "Change saved",
  SentAgain: "Issued again",
  Paid: "Payment",
  Credited: "Credit",
  Voided: "Voided",
};

export function InvoicePage({ id }: { id: InvoiceId }) {
  const invoice = useInvoiceQuery(id);
  const navigate = useNavigate();
  return (
    <main className="page">
      <p>
        <button type="button" className="link" onClick={() => void navigate(-1)}>
          ← Back
        </button>
      </p>
      {invoice.error ? (
        <Trouble error={invoice.error} retry={invoice.refetch} />
      ) : invoice.data ? (
        <Invoice invoice={invoice.data} />
      ) : (
        <Loading />
      )}
    </main>
  );
}

function Invoice({ invoice }: { invoice: InvoiceDetail }) {
  const { summary, terms, taxes } = invoice;
  return (
    <>
      <h1>{summary.number ? `Invoice ${summary.number}` : "Draft invoice"}</h1>
      <p className="about">
        {terms.customer.name}, {terms.customer.region} · {statuses[summary.status]}
        {summary.issuedOn && ` · Issued ${date(summary.issuedOn)}`}
        {summary.dueOn && ` · Due ${date(summary.dueOn)}`}
      </p>
      <Section title="What was sold">
        <p className="quiet">
          Work from {date(terms.work.from)} to {date(terms.work.to)}
        </p>
        <div className="scroll">
          <table>
            <thead>
              <tr>
                <th scope="col">Description</th>
                <th scope="col" className="number">Price</th>
                <th scope="col" className="number">Tax rate</th>
                <th scope="col" className="number">Sales tax</th>
              </tr>
            </thead>
            <tbody>
              {terms.lines.map((line, index) => {
                const tax = taxes[index];
                return (
                  <tr key={index}>
                    <td>{line.description}</td>
                    <td className="number">{cents(line.net)}</td>
                    <td className="number">{tax ? `${tax.basisPoints / 100}%` : "–"}</td>
                    <td className="number">{tax ? cents(tax.amount) : "–"}</td>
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
              </tr>
            </tfoot>
          </table>
        </div>
        <p>With tax: {cents(summary.gross)}. Left to settle: {cents(summary.outstanding)}.</p>
      </Section>
      <Section title="What happened">
        <ol className="activity">
          {invoice.activity.map((entry, index) => (
            <li key={index}>
              <time dateTime={entry.on}>{date(entry.on)}</time>
              <span>{activities[entry.what]}</span>
              <span>{entry.amount === null ? "" : cents(entry.amount)}</span>
              <span className="quiet">{entry.note}</span>
            </li>
          ))}
        </ol>
      </Section>
    </>
  );
}
