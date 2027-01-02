import { Anchor, Button, Table, Text } from "@mantine/core";
import { useState } from "react";
import { Link } from "react-router";
import type { Report } from "../api/types";
import { date } from "../format";
import { useMoney } from "../money";
import { DataTable, LongText, NumberCell, Section } from "../ui";

const atFirst = 10;

/** Invoices that were issued in one year and count in another. */
export function CrossYearInvoices({ report }: { report: Report }) {
  const { whole } = useMoney();
  const orDash = (money: number) => (money === 0 ? "–" : whole(money));
  const [all, setAll] = useState(false);
  const count = report.crossYearInvoices.length;
  const changed = report.crossYearInvoices.some((invoice) => invoice.adjustedThisYear !== 0);
  return (
    <Section title="Invoices that cross a year">
      {count === 0 ? (
        <Text c="dimmed">Every invoice issued in {report.year} counts in {report.year}, and no others do.</Text>
      ) : (
        <DataTable
          columns={[
            "Invoice",
            "Customer",
            "Issued",
            { number: "Net after credit notes" },
            { number: `Before ${report.year}` },
            { number: `In ${report.year}` },
            ...(changed ? [{ number: "In the adjustment" }] : []),
            "Still to come",
          ]}
        >
          <Table.Tbody>
            {(all ? report.crossYearInvoices : report.crossYearInvoices.slice(0, atFirst)).map((invoice) => (
              <Table.Tr key={invoice.invoiceId}>
                <Table.Td><Anchor inherit component={Link} to={`/invoices/${invoice.invoiceId}`}>{invoice.number}</Anchor></Table.Td>
                <Table.Td><LongText>{invoice.customer}</LongText></Table.Td>
                <Table.Td>{date(invoice.issuedOn)}</Table.Td>
                <NumberCell>{whole(invoice.netAfterCreditNotes)}</NumberCell>
                <NumberCell>{orDash(invoice.recognizedBefore)}</NumberCell>
                <NumberCell>{orDash(invoice.recognizedThisYear)}</NumberCell>
                {changed && <NumberCell>{orDash(invoice.adjustedThisYear)}</NumberCell>}
                <Table.Td>{invoice.awaiting ? `${whole(invoice.unrecognized)} ${reasonToWait[invoice.awaiting]}` : "–"}</Table.Td>
              </Table.Tr>
            ))}
          </Table.Tbody>
        </DataTable>
      )}
      {count > atFirst && !all && <Button variant="default" mt="md" onClick={() => { setAll(true); }}>Show all {count}</Button>}
    </Section>
  );
}

const reasonToWait = { AwaitingPayment: "when it is paid", AwaitingWork: "when the work is done" };
