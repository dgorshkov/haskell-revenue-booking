import { useState } from "react";
import { useAddSampleYearMutation } from "../api/api";
import type { Business, CompanyId } from "../api/types";
import { parseMoney, thisYear, today } from "../format";
import { Field, Form, MoneyField } from "../ui";

const businesses: Record<Business, string> = {
  Projects: "Projects",
  Subscriptions: "Subscriptions",
  LongSubscriptions: "Subscriptions of up to three years",
  ProjectsAndSubscriptions: "Projects and subscriptions",
};

/** Fills a year with made-up invoices, payments and credits. */
export function GenerateYear({ id, startedIn }: { id: CompanyId; startedIn: number }) {
  const last = thisYear();
  const [year, setYear] = useState(last);
  const [business, setBusiness] = useState<Business>("Projects");
  const [sales, setSales] = useState("1,000,000");
  const [invoices, setInvoices] = useState("50");
  const [generate, result] = useAddSampleYearMutation();

  const submit = () => {
    const money = parseMoney(sales);
    if (money === undefined) return;
    const seed = Math.floor(Math.random() * 1_000_000);
    return generate({ company: id, body: { on: today(), plan: { year, business, sales: money, invoices: Number(invoices), seed } } });
  };

  return (
    <details className="section">
      <summary>Generate a year of invoices</summary>
      <Form title="Generate a year of invoices" submit="Generate" busy={result.isLoading} error={result.error} onSubmit={submit}>
        <div className="fields">
          <Field label="Year to fill">
            <select value={year} onChange={(event) => { setYear(Number(event.target.value)); }}>
              {Array.from({ length: last - startedIn + 1 }, (_, index) => (
                <option key={index}>{last - index}</option>
              ))}
            </select>
          </Field>
          <Field label="Kind of business">
            <select value={business} onChange={(event) => { setBusiness(event.target.value as Business); }}>
              {Object.entries(businesses).map(([value, name]) => (
                <option key={value} value={value}>
                  {name}
                </option>
              ))}
            </select>
          </Field>
          <MoneyField label="Sales in the year" value={sales} change={setSales} />
          <Field label="Number of invoices">
            <input type="number" required min={1} value={invoices} onChange={(event) => { setInvoices(event.target.value); }} />
          </Field>
        </div>
      </Form>
      {result.data && <p role="status">{result.data.added === 1 ? "1 invoice was" : `${result.data.added} invoices were`} added.</p>}
    </details>
  );
}
