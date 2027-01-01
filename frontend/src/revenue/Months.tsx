import { Accordion, Anchor, Group, Table, Text } from "@mantine/core";
import { Link } from "react-router";
import type { Cause, Report, ReportLine } from "../api/types";
import { date, monthName } from "../format";
import { useMoney } from "../money";
import { DataTable, LongText, NumberCell, OpeningRows, Section } from "../ui";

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
  const linesIn = (month: number) => report.lines.filter((line) => Number(line.on.slice(5, 7)) === month);
  return (
    <Section title="Sales by month">
      <OpeningRows>
        {report.months.map(({ month, sales }) => {
          const lines = linesIn(month);
          return (
            <Accordion.Item key={month} value={String(month)}>
              <Accordion.Control disabled={lines.length === 0}>
                <Group component="span" gap="md" wrap="nowrap">
                  <Text component="span" w={88}>{monthName(month)}</Text>
                  <Text component="span" size="sm" c="dimmed" flex={1}>{bookings(lines.length)}</Text>
                  <span>{whole(sales)}</span>
                </Group>
              </Accordion.Control>
              <Accordion.Panel><Lines lines={lines} /></Accordion.Panel>
            </Accordion.Item>
          );
        })}
      </OpeningRows>
    </Section>
  );
}

const bookings = (count: number) => (count === 0 ? "" : count === 1 ? "1 booking" : `${count} bookings`);

function Lines({ lines }: { lines: ReportLine[] }) {
  const { exact } = useMoney();
  return (
    <DataTable columns={["Date", "Invoice", "Customer", "Why it counts", { number: "Amount" }]}>
      <Table.Tbody>
        {lines.map((line, index) => (
          <Table.Tr key={index}>
            <Table.Td>{date(line.on)}</Table.Td>
            <Table.Td><Anchor inherit component={Link} to={`/invoices/${line.invoice}`}>{line.number}</Anchor></Table.Td>
            <Table.Td><LongText>{line.customer}</LongText></Table.Td>
            <Table.Td>{causes[line.cause]}</Table.Td>
            <NumberCell>{exact(line.amount)}</NumberCell>
          </Table.Tr>
        ))}
      </Table.Tbody>
    </DataTable>
  );
}
