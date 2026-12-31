import { useState } from "react";
import { Link } from "react-router";
import { useSalesTaxQuery } from "../api/api";
import type { CompanyId, DecidedBy, RatePeriod, RuleUse, TaxedLine } from "../api/types";
import { date, percent } from "../format";
import { useMoney } from "../money";
import { Loading, Section, Source, Trouble } from "../ui";

const deciding: Record<DecidedBy, string> = {
  ServiceStart: "The day the service starts decides the rate.",
  PaymentDue: "The day the payment is due decides the rate.",
  InvoiceDate: "The date of the invoice decides the rate.",
};

/** Each rule opens to the invoice lines it was used on. */
export function SalesTaxRules({ company, year }: { company: CompanyId; year: number }) {
  const { data: uses, error, refetch } = useSalesTaxQuery({ company, year });
  const [open, setOpen] = useState<string>();
  const { whole } = useMoney();
  return (
    <Section title="Sales tax">
      <p className="quiet">Open a rule to see where this company used it. What counts here is the day that decides the rate, and credits are
        left out. The revenue page counts sales tax in the year of the invoice, less credits.</p>
      {error && <Trouble error={error} retry={refetch} />}
      {!uses && !error && <Loading />}
      <ul className="months">
        {uses?.map((use) => {
          const key = `${use.rule.region} ${use.rule.category} ${use.rule.name}`;
          return (
            <li key={key}>
              <button type="button" className="month tax-rule" aria-expanded={open === key} onClick={() => { setOpen(open === key ? undefined : key); }}>
                <span>
                  {use.rule.regionName}, {use.rule.categoryName}
                </span>
                <span>
                  {use.rule.name} {rates(use.rule.rates)}
                </span>
                <span className="quiet">{used(use.lines.length)}</span>
                <span className="number">{whole(use.tax)}</span>
              </button>
              {open === key && <Use use={use} year={year} />}
            </li>
          );
        })}
      </ul>
    </Section>
  );
}

const used = (count: number) => (count === 0 ? "Not used" : count === 1 ? "1 line" : `${count} lines`);

/** Like "0% until Sep 30, 2025, then 6.5%". */
const rates = (periods: RatePeriod[]) =>
  periods
    .map(({ to, basisPoints }, index) => (index < periods.length - 1 ? `${percent(basisPoints)} until ${date(to)}` : percent(basisPoints)))
    .join(", then ");

function Use({ use: { rule, lines }, year }: { use: RuleUse; year: number }) {
  return (
    <div className="opened">
      <p>
        {deciding[rule.decidedBy]} <Source citation={rule.citation} />
      </p>
      {lines.length === 0 ? <p>No invoice of this company needed this rule in {year}.</p> : <Lines lines={lines} />}
    </div>
  );
}

function Lines({ lines }: { lines: TaxedLine[] }) {
  const { exact } = useMoney();
  return (
    <div className="scroll">
      <table>
        <thead>
          <tr>
            <th scope="col">Deciding day</th>
            <th scope="col">Invoice</th>
            <th scope="col">Customer</th>
            <th scope="col" className="number">Price</th>
            <th scope="col" className="number">Rate</th>
            <th scope="col" className="number">Sales tax</th>
          </tr>
        </thead>
        <tbody>
          {lines.map((line, index) => (
            <tr key={index}>
              <td>{date(line.decidedOn)}</td>
              <td><Link to={`/invoices/${line.invoice}`}>{line.number}</Link></td>
              <td>{line.customer}</td>
              <td className="number">{exact(line.net)}</td>
              <td className="number">{percent(line.basisPoints)}</td>
              <td className="number">{exact(line.tax)}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}
