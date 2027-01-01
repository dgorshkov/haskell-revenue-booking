import { Accordion, Anchor, Table, Text } from "@mantine/core";
import { Link } from "react-router";
import { useSalesTaxQuery } from "../api/api";
import type { CompanyId, DecidedBy, RatePeriod, SalesTaxByRule, TaxedLineItem } from "../api/types";
import { date, percent } from "../format";
import { useMoney } from "../money";
import { DataTable, Loading, LongText, NumberCell, OpeningRows, Section, Source, Trouble } from "../ui";
import classes from "./SalesTaxRules.module.css";

const deciding: Record<DecidedBy, string> = {
  ServiceStart: "The day the service starts decides the rate.",
  PaymentDue: "The day the payment is due decides the rate.",
  InvoiceDate: "The date of the invoice decides the rate.",
};

/** Each rule opens to the line items it was used on. */
export function SalesTaxRules({ companyId, year }: { companyId: CompanyId; year: number }) {
  const { data: uses, error, refetch } = useSalesTaxQuery({ companyId, year });
  const { whole } = useMoney();
  return (
    <Section title="Sales tax">
      <Text c="dimmed" size="sm" mb="sm">Open a rule to see where this company used it. What counts here is the day that decides the rate, and credit notes are
        left out. The revenue page counts sales tax in the year of the invoice, less credit notes.</Text>
      {error && <Trouble error={error} retry={refetch} />}
      {!uses && !error && <Loading />}
      <OpeningRows>
        {uses?.map((use) => {
          // The value ends up in ids, where a space is not allowed.
          const key = `${use.rule.region} ${use.rule.category} ${use.rule.name}`.replaceAll(" ", "-");
          return (
            <Accordion.Item key={key} value={key}>
              <Accordion.Control>
                <span className={classes.rule}>
                  <span>
                    {use.rule.regionName}, {use.rule.categoryName}
                  </span>
                  <span className={classes.quiet}>
                    {use.rule.name} {rates(use.rule.rates)}
                  </span>
                  <span className={classes.quiet}>{used(use.lineItems.length)}</span>
                  <span className={classes.amount}>{whole(use.tax)}</span>
                </span>
              </Accordion.Control>
              <Accordion.Panel><Use use={use} year={year} /></Accordion.Panel>
            </Accordion.Item>
          );
        })}
      </OpeningRows>
    </Section>
  );
}

const used = (count: number) => (count === 0 ? "Not used" : count === 1 ? "1 line item" : `${count} line items`);

/** Like "0% until Sep 30, 2025, then 6.5%". */
const rates = (periods: RatePeriod[]) =>
  periods
    .map(({ to, basisPoints }, index) => (index < periods.length - 1 ? `${percent(basisPoints)} until ${date(to)}` : percent(basisPoints)))
    .join(", then ");

function Use({ use: { rule, lineItems }, year }: { use: SalesTaxByRule; year: number }) {
  return (
    <>
      <Text size="sm" mb="xs">
        {deciding[rule.decidedBy]} <Source citation={rule.citation} />
      </Text>
      {lineItems.length === 0 ? <Text size="sm">No invoice of this company needed this rule in {year}.</Text> : <LineItems lineItems={lineItems} />}
    </>
  );
}

function LineItems({ lineItems }: { lineItems: TaxedLineItem[] }) {
  const { exact } = useMoney();
  return (
    <DataTable columns={["Deciding day", "Invoice", "Customer", { number: "Price" }, { number: "Rate" }, { number: "Sales tax" }]}>
      <Table.Tbody>
        {lineItems.map((item, index) => (
          <Table.Tr key={index}>
            <Table.Td>{date(item.decidedOn)}</Table.Td>
            <Table.Td><Anchor inherit component={Link} to={`/invoices/${item.invoiceId}`}>{item.number}</Anchor></Table.Td>
            <Table.Td><LongText>{item.customer}</LongText></Table.Td>
            <NumberCell>{exact(item.net)}</NumberCell>
            <NumberCell>{percent(item.basisPoints)}</NumberCell>
            <NumberCell>{exact(item.tax)}</NumberCell>
          </Table.Tr>
        ))}
      </Table.Tbody>
    </DataTable>
  );
}
