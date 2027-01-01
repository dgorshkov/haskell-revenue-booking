import { Button, Fieldset } from "@mantine/core";
import { IconPlus, IconTrash } from "@tabler/icons-react";
import { useRef, useState, type ReactNode } from "react";
import { useRulesQuery } from "../api/api";
import type { Day, InvoiceContent, Jurisdiction, SalesTaxRule } from "../api/types";
import { editable, parseMoney, today } from "../format";
import { Choice, CountField, DayField, Fields, Form, Loading, MoneyField, TextField, Trouble, type QueryError } from "../ui";

interface Props {
  title: string;
  submit: string;
  jurisdiction: Jurisdiction;
  content?: InvoiceContent;
  busy: boolean;
  error: QueryError | undefined;
  onSubmit: (on: Day, content: InvoiceContent) => unknown;
  onCancel?: () => void;
  /** Another button. */
  extra?: ReactNode;
}

/** What an invoice says. The places and kinds on offer are the ones that have rules. */
export function InvoiceForm({ jurisdiction, busy, ...props }: Props) {
  const rules = useRulesQuery(jurisdiction);
  if (rules.error) return <Trouble error={rules.error} retry={rules.refetch} />;
  const known = rules.data?.at(-1)?.salesTax;
  return known ? <InvoiceFields known={known} busy={busy || rules.isFetching} {...props} /> : <Loading />;
}

interface LineItemInput {
  key: number;
  description: string;
  category: string;
  price: string;
}

function InvoiceFields({ known, content, onSubmit, ...form }: Omit<Props, "jurisdiction"> & { known: SalesTaxRule[] }) {
  const places = new Map(known.map((rule) => [rule.region, rule.regionName]));
  const kinds = new Map(known.map((rule) => [rule.category, rule.categoryName]));
  const newLineItem = (key: number): LineItemInput => ({ key, description: "", category: known[0]?.category ?? "", price: "" });

  const [customer, setCustomer] = useState(content?.customer.name ?? "");
  const [region, setRegion] = useState(content?.customer.region ?? known[0]?.region ?? "");
  const [from, setFrom] = useState(content?.work.from ?? today());
  const [to, setTo] = useState(content?.work.to ?? today());
  const [paymentDays, setPaymentDays] = useState(String(content?.paymentDays ?? 30));
  const [on, setOn] = useState(today());
  const [lineItems, setLineItems] = useState<LineItemInput[]>(
    content?.lines.map(({ description, category, net }, key) => ({ key, description, category, price: editable(net) })) ?? [newLineItem(0)],
  );
  const addButton = useRef<HTMLButtonElement>(null);
  // What was chosen may not be on offer, because the company can change to one in another country.
  const offered = (options: Map<string, string>, chosen: string) => (options.has(chosen) ? chosen : ([...options.keys()][0] ?? ""));
  const place = offered(places, region);
  const setLineItem = (key: number, change: Partial<LineItemInput>) => {
    setLineItems(lineItems.map((item) => (item.key === key ? { ...item, ...change } : item)));
  };

  const submit = () => {
    const lines = lineItems.flatMap(({ description, category, price }) => {
      const net = parseMoney(price);
      return net === undefined ? [] : [{ description, category: offered(kinds, category), net }];
    });
    if (lines.length < lineItems.length) return;
    return onSubmit(on, { customer: { name: customer, region: place }, work: { from, to }, lines, paymentDays: Number(paymentDays) });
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
      {lineItems.map((item, index) => (
        <Fieldset key={item.key} legend={`Line item ${index + 1}`} radius="lg">
          <Fields>
            <TextField label="Description" value={item.description} change={(description) => { setLineItem(item.key, { description }); }} />
            <Choice label="Kind" options={choices(kinds)} value={offered(kinds, item.category)} change={(category) => { setLineItem(item.key, { category }); }} />
            <MoneyField label="Price without tax" value={item.price} change={(price) => { setLineItem(item.key, { price }); }} />
            {lineItems.length > 1 && (
              <Button
                variant="subtle"
                color="gray"
                justify="start"
                leftSection={<IconTrash size={16} />}
                aria-label={`Remove line item ${index + 1}`}
                onClick={() => {
                  setLineItems(lineItems.filter((other) => other !== item));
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
          onClick={() => { setLineItems([...lineItems, newLineItem(Math.max(...lineItems.map((item) => item.key)) + 1)]); }}
        >
          Add a line item
        </Button>
      </div>
    </Form>
  );
}

const choices = (names: Map<string, string>) => [...names].map(([value, label]) => ({ value, label }));
