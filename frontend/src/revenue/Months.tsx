import { useState } from "react";
import { Link } from "react-router";
import type { Cause, Report, ReportLine } from "../api/types";
import { date, monthName } from "../format";
import { useMoney } from "../money";
import { Section } from "../ui";

const causes: Record<Cause, string> = {
  PaymentArrived: "Payment arrived",
  PaymentFellDue: "Payment fell due",
  WorkDone: "Work done",
  DeferralEnded: "Could not wait any longer",
  CreditGiven: "Credit given",
};

/** Sales by month. Each month opens to the bookings behind it. */
export function Months({ report }: { report: Report }) {
  const { whole } = useMoney();
  const [open, setOpen] = useState<number>();
  const linesIn = (month: number) => report.lines.filter((line) => Number(line.on.slice(5, 7)) === month);
  return (
    <Section title="Sales by month">
      <ul className="months">
        {report.months.map(({ month, sales }) => {
          const lines = linesIn(month);
          const isOpen = open === month;
          return (
            <li key={month}>
              <button
                type="button"
                className="month"
                aria-expanded={isOpen}
                disabled={lines.length === 0}
                onClick={() => { setOpen(isOpen ? undefined : month); }}
              >
                <span>{monthName(month)}</span>
                <span className="quiet">{bookings(lines.length)}</span>
                <span className="number">{whole(sales)}</span>
              </button>
              {isOpen && <Lines lines={lines} />}
            </li>
          );
        })}
      </ul>
    </Section>
  );
}

const bookings = (count: number) => (count === 0 ? "" : count === 1 ? "1 booking" : `${count} bookings`);

function Lines({ lines }: { lines: ReportLine[] }) {
  const { exact } = useMoney();
  return (
    <div className="scroll">
      <table>
        <thead>
          <tr>
            <th scope="col">Date</th>
            <th scope="col">Invoice</th>
            <th scope="col">Customer</th>
            <th scope="col">Why it counts</th>
            <th scope="col" className="number">Amount</th>
          </tr>
        </thead>
        <tbody>
          {lines.map((line, index) => (
            <tr key={index}>
              <td>{date(line.on)}</td>
              <td><Link to={`/invoices/${line.invoice}`}>{line.number}</Link></td>
              <td>{line.customer}</td>
              <td>{causes[line.cause]}</td>
              <td className="number">{exact(line.amount)}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}
