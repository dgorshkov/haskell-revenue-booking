import { useRef, useState, type ReactNode } from "react";
import { useRulesQuery } from "../api/api";
import type { Day, Jurisdiction, SalesTaxRule, Terms } from "../api/types";
import { editable, parseMoney, today } from "../format";
import { DayField, Field, Form, Loading, MoneyField, TextField, Trouble, type QueryError } from "../ui";

interface Props {
  title: string;
  submit: string;
  jurisdiction: Jurisdiction;
  terms?: Terms;
  busy: boolean;
  error: QueryError | undefined;
  onSubmit: (on: Day, terms: Terms) => unknown;
  onCancel?: () => void;
  /** Another button. */
  extra?: ReactNode;
}

/** What an invoice says. The places and kinds on offer are the ones that have rules. */
export function TermsForm({ jurisdiction, busy, ...props }: Props) {
  const rules = useRulesQuery(jurisdiction);
  if (rules.error) return <Trouble error={rules.error} retry={rules.refetch} />;
  const known = rules.data?.at(-1)?.salesTax;
  return known ? <Fields known={known} busy={busy || rules.isFetching} {...props} /> : <Loading />;
}

interface LineInput {
  key: number;
  description: string;
  category: string;
  price: string;
}

function Fields({ known, terms, onSubmit, ...form }: Omit<Props, "jurisdiction"> & { known: SalesTaxRule[] }) {
  const places = new Map(known.map((rule) => [rule.region, rule.regionName]));
  const kinds = new Map(known.map((rule) => [rule.category, rule.categoryName]));
  const newLine = (key: number): LineInput => ({ key, description: "", category: known[0]?.category ?? "", price: "" });

  const [customer, setCustomer] = useState(terms?.customer.name ?? "");
  const [region, setRegion] = useState(terms?.customer.region ?? known[0]?.region ?? "");
  const [from, setFrom] = useState(terms?.work.from ?? today());
  const [to, setTo] = useState(terms?.work.to ?? today());
  const [paymentDays, setPaymentDays] = useState(String(terms?.paymentDays ?? 30));
  const [on, setOn] = useState(today());
  const [lines, setLines] = useState<LineInput[]>(
    terms?.lines.map((line, key) => ({ key, description: line.description, category: line.category, price: editable(line.net) })) ?? [newLine(0)],
  );
  const addButton = useRef<HTMLButtonElement>(null);
  // What was chosen may not be on offer, because the company can change to one in another country.
  const offered = (options: Map<string, string>, chosen: string) => (options.has(chosen) ? chosen : ([...options.keys()][0] ?? ""));
  const place = offered(places, region);
  const setLine = (key: number, change: Partial<LineInput>) => {
    setLines(lines.map((line) => (line.key === key ? { ...line, ...change } : line)));
  };

  const submit = () => {
    const read = lines.flatMap(({ description, category, price }) => {
      const net = parseMoney(price);
      return net === undefined ? [] : [{ description, category: offered(kinds, category), net }];
    });
    if (read.length < lines.length) return;
    return onSubmit(on, { customer: { name: customer, region: place }, work: { from, to }, lines: read, paymentDays: Number(paymentDays) });
  };

  return (
    <Form {...form} onSubmit={submit}>
      <div className="fields">
        <TextField label="Customer" value={customer} change={setCustomer} />
        <Choice label="Place" options={places} value={place} change={setRegion} />
        <DayField label="Work starts" later value={from} change={setFrom} />
        <DayField label="Work ends" later value={to} change={setTo} />
        <Field label="Days to pay">
          <input type="number" required min={0} value={paymentDays} onChange={(event) => { setPaymentDays(event.target.value); }} />
        </Field>
        <DayField label="Date of this entry" value={on} change={setOn} />
      </div>
      {lines.map((line, index) => (
        <fieldset key={line.key} className="fields">
          <legend>Line {index + 1}</legend>
          <TextField label="Description" value={line.description} change={(description) => { setLine(line.key, { description }); }} />
          <Choice label="Kind" options={kinds} value={offered(kinds, line.category)} change={(category) => { setLine(line.key, { category }); }} />
          <MoneyField label="Price without tax" value={line.price} change={(price) => { setLine(line.key, { price }); }} />
          {lines.length > 1 && (
            <button
              type="button"
              aria-label={`Remove line ${index + 1}`}
              onClick={() => {
                setLines(lines.filter((other) => other !== line));
                addButton.current?.focus();
              }}
            >
              Remove
            </button>
          )}
        </fieldset>
      ))}
      <p>
        <button ref={addButton} type="button" onClick={() => { setLines([...lines, newLine(Math.max(...lines.map((line) => line.key)) + 1)]); }}>
          Add a line
        </button>
      </p>
    </Form>
  );
}

function Choice({ label, options, value, change }: { label: string; options: Map<string, string>; value: string; change: (value: string) => void }) {
  return (
    <Field label={label}>
      <select value={value} onChange={(event) => { change(event.target.value); }}>
        {[...options].map(([key, name]) => (
          <option key={key} value={key}>
            {name}
          </option>
        ))}
      </select>
    </Field>
  );
}
