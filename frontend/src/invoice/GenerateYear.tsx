import { Alert, Button, Modal } from "@mantine/core";
import { useDisclosure } from "@mantine/hooks";
import { IconCircleCheck, IconSparkles } from "@tabler/icons-react";
import { useState } from "react";
import { useAddSampleYearMutation } from "../api/api";
import type { Business, CompanyId } from "../api/types";
import { parseMoney, thisYear, today } from "../format";
import { Choice, CountField, Fields, Form, MoneyField } from "../ui";

const businesses: Record<Business, string> = {
  Projects: "Projects",
  Subscriptions: "Subscriptions",
  LongSubscriptions: "Subscriptions of up to three years",
  ProjectsAndSubscriptions: "Projects and subscriptions",
};

interface Props {
  id: CompanyId;
  startedIn: number;
}

const title = "Generate a year of invoices";

/** Fills a year with made-up invoices, payments and credit notes. */
export function GenerateYear(props: Props) {
  const [opened, { open, close }] = useDisclosure();
  return (
    <>
      <Button variant="default" leftSection={<IconSparkles size={16} />} onClick={open}>
        Generate a year
      </Button>
      <Modal opened={opened} onClose={close} title={title} closeButtonProps={{ "aria-label": "Close" }} radius="lg" size="lg">
        <YearForm {...props} />
      </Modal>
    </>
  );
}

function YearForm({ id, startedIn }: Props) {
  const last = thisYear();
  const [year, setYear] = useState(String(last));
  const [business, setBusiness] = useState<string>("Projects");
  const [netTotal, setNetTotal] = useState("1,000,000");
  const [invoices, setInvoices] = useState("50");
  const [generate, result] = useAddSampleYearMutation();

  const submit = () => {
    const money = parseMoney(netTotal);
    if (money === undefined) return;
    const seed = Math.floor(Math.random() * 1_000_000);
    const plan = { year: Number(year), business: business as Business, netTotal: money, invoices: Number(invoices), seed };
    return generate({ companyId: id, body: { on: today(), plan } });
  };

  return (
    <Form title={title} submit="Generate" busy={result.isLoading} error={result.error} onSubmit={submit}>
      <Fields>
        <Choice first label="Year to fill" options={Array.from({ length: last - startedIn + 1 }, (_, index) => String(last - index))} value={year} change={setYear} />
        <Choice label="Kind of business" options={Object.entries(businesses).map(([value, label]) => ({ value, label }))} value={business} change={setBusiness} />
        <MoneyField label="Net total of the invoices" value={netTotal} change={setNetTotal} />
        <CountField label="Number of invoices" min={1} value={invoices} change={setInvoices} />
      </Fields>
      {result.data && (
        <Alert role="status" color="green" icon={<IconCircleCheck />}>
          {result.data.added === 1 ? "1 invoice was" : `${result.data.added} invoices were`} added.
        </Alert>
      )}
    </Form>
  );
}
