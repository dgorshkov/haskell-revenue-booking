import { Accordion, Anchor, Group, Table, Text } from "@mantine/core";
import { Link } from "react-router";
import type { Cause, Report, ReportEntry } from "../api/types";
import { date, monthName } from "../format";
import { useMoney } from "../money";
import { DataTable, LongText, NumberCell, OpeningRows, Section } from "../ui";

const causes: Record<Cause, string> = {
  PaymentReceived: "Payment received",
  PaymentFellDue: "Payment fell due",
  WorkDone: "Work done",
  DeferralEnded: "Could not wait any longer",
  CreditNoteIssued: "Credit note issued",
};

/** Recognized by month. Each month opens to the entries behind it. */
export function Months({ report }: { report: Report }) {
  const { whole } = useMoney();
  const entriesIn = (month: number) => report.entries.filter((entry) => Number(entry.on.slice(5, 7)) === month);
  return (
    <Section title="Recognized by month">
      <OpeningRows>
        {report.months.map(({ month, fromInvoices }) => {
          const entries = entriesIn(month);
          return (
            <Accordion.Item key={month} value={String(month)}>
              <Accordion.Control disabled={entries.length === 0}>
                <Group component="span" gap="md" wrap="nowrap">
                  <Text component="span" w={88}>{monthName(month)}</Text>
                  <Text component="span" size="sm" c="dimmed" flex={1}>{count(entries.length)}</Text>
                  <span>{whole(fromInvoices)}</span>
                </Group>
              </Accordion.Control>
              <Accordion.Panel><Entries entries={entries} /></Accordion.Panel>
            </Accordion.Item>
          );
        })}
      </OpeningRows>
    </Section>
  );
}

const count = (entries: number) => (entries === 0 ? "" : entries === 1 ? "1 entry" : `${entries} entries`);

function Entries({ entries }: { entries: ReportEntry[] }) {
  const { exact } = useMoney();
  return (
    <DataTable columns={["Date", "Invoice", "Customer", "Why it counts", { number: "Amount" }]}>
      <Table.Tbody>
        {entries.map((entry, index) => (
          <Table.Tr key={index}>
            <Table.Td>{date(entry.on)}</Table.Td>
            <Table.Td><Anchor inherit component={Link} to={`/invoices/${entry.invoiceId}`}>{entry.number}</Anchor></Table.Td>
            <Table.Td><LongText>{entry.customer}</LongText></Table.Td>
            <Table.Td>{causes[entry.cause]}</Table.Td>
            <NumberCell>{exact(entry.amount)}</NumberCell>
          </Table.Tr>
        ))}
      </Table.Tbody>
    </DataTable>
  );
}
