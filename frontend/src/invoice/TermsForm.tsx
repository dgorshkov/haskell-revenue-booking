import { Button, Fieldset } from "@mantine/core";
import { IconPlus, IconTrash } from "@tabler/icons-react";
import { useRef, useState, type ReactNode } from "react";
import { useRulesQuery } from "../api/api";
import type { Day, Jurisdiction, SalesTaxRule, Terms } from "../api/types";
import { editable, parseMoney, today } from "../format";
import { Choice, CountField, DayField, Fields, Form, Loading, MoneyField, TextField, Trouble, type QueryError } from "../ui";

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
  return known ? <TermsFields known={known} busy={busy || rules.isFetching} {...props} /> : <Loading />;
}

interface LineInput {
  key: number;
  description: string;
  category: string;
  price: string;
}

function TermsFields({ known, terms, onSubmit, ...form }: Omit<Props, "jurisdiction"> & { known: SalesTaxRule[] }) {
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
      <Fields>
        <TextField first label="Customer" value={customer} change={setCustomer} />
        <Choice label="Place" options={choices(places)} value={place} change={setRegion} />
        <DayField label="Work starts" later value={from} change={setFrom} />
        <DayField label="Work ends" later value={to} change={setTo} />
        <CountField label="Days to pay" min={0} value={paymentDays} change={setPaymentDays} />
        <DayField label="Date of this entry" value={on} change={setOn} />
      </Fields>
      {lines.map((line, index) => (
        <Fieldset key={line.key} legend={`Line ${index + 1}`} radius="lg">
          <Fields>
            <TextField label="Description" value={line.description} change={(description) => { setLine(line.key, { description }); }} />
            <Choice label="Kind" options={choices(kinds)} value={offered(kinds, line.category)} change={(category) => { setLine(line.key, { category }); }} />
            <MoneyField label="Price without tax" value={line.price} change={(price) => { setLine(line.key, { price }); }} />
            {lines.length > 1 && (
              <Button
                variant="subtle"
                color="gray"
                justify="start"
                leftSection={<IconTrash size={16} />}
                aria-label={`Remove line ${index + 1}`}
                onClick={() => {
                  setLines(lines.filter((other) => other !== line));
                  addButton.current?.focus();
                }}
              >
                Remove
              </Button>
            )}
          </Fields>
        </Fieldset>
      ))}
      <div>
        <Button
          ref={addButton}
          variant="light"
          leftSection={<IconPlus size={16} />}
          onClick={() => { setLines([...lines, newLine(Math.max(...lines.map((line) => line.key)) + 1)]); }}
        >
          Add a line
        </Button>
      </div>
    </Form>
  );
}

const choices = (names: Map<string, string>) => [...names].map(([value, label]) => ({ value, label }));
