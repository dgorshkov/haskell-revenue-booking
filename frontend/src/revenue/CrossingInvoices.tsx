import { useState } from "react";
import { Link } from "react-router";
import type { Report } from "../api/types";
import { date } from "../format";
import { useMoney } from "../money";
import { Section } from "../ui";

const atFirst = 10;

/** Invoices that were issued in one year and count in another. */
export function CrossingInvoices({ report }: { report: Report }) {
  const { whole } = useMoney();
  const orDash = (money: number) => (money === 0 ? "–" : whole(money));
  const [all, setAll] = useState(false);
  const count = report.crossing.length;
  const changed = report.crossing.some((invoice) => invoice.adjusted !== 0);
  return (
    <Section title="Invoices that cross a year">
      {count === 0 ? (
        <p className="quiet">Every invoice issued in {report.year} counts in {report.year}, and no others do.</p>
      ) : (
        <div className="scroll">
          <table>
            <thead>
              <tr>
                <th scope="col">Invoice</th>
                <th scope="col">Customer</th>
                <th scope="col">Issued</th>
                <th scope="col" className="number">Price</th>
                <th scope="col" className="number">Before {report.year}</th>
                <th scope="col" className="number">In {report.year}</th>
                {changed && <th scope="col" className="number">In the adjustment</th>}
                <th scope="col">Still to come</th>
              </tr>
            </thead>
            <tbody>
              {(all ? report.crossing : report.crossing.slice(0, atFirst)).map((invoice) => (
                <tr key={invoice.invoice}>
                  <td><Link to={`/invoices/${invoice.invoice}`}>{invoice.number}</Link></td>
                  <td>{invoice.customer}</td>
                  <td>{date(invoice.issuedOn)}</td>
                  <td className="number">{whole(invoice.price)}</td>
                  <td className="number">{orDash(invoice.before)}</td>
                  <td className="number">{orDash(invoice.here)}</td>
                  {changed && <td className="number">{orDash(invoice.adjusted)}</td>}
                  <td>{invoice.awaiting ? `${whole(invoice.remaining)} ${reasonToWait[invoice.awaiting]}` : "–"}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
      {count > atFirst && !all && (
        <button type="button" className="more" onClick={() => { setAll(true); }}>
          Show all {count}
        </button>
      )}
    </Section>
  );
}

const reasonToWait = { AwaitingPayment: "when it is paid", AwaitingWork: "when the work is done" };
