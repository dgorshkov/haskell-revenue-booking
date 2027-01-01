import { Anchor, SimpleGrid, Stack, Table, Text, Timeline } from "@mantine/core";
import { IconArrowLeft } from "@tabler/icons-react";
import { useRef } from "react";
import { Link, useLocation } from "react-router";
import { invoicesOf } from "../address";
import { useCompaniesQuery, useInvoiceQuery, useRulesQuery } from "../api/api";
import type { CompanyId, InvoiceContent, InvoiceDetail, InvoiceId, Jurisdiction, LineItem, LineTax, RecognitionByMethod, RecognitionByYear, Status } from "../api/types";
import { date, percent } from "../format";
import { InCurrencyOf, useMoney } from "../money";
import { useTitle } from "../title";
import { DataTable, Heading, Loading, LongText, Notice, NumberCell, Section, Source, Trouble } from "../ui";
import { Actions } from "./Actions";
import { StatusBadge } from "./StatusBadge";
import { activities } from "./words";

export function InvoicePage({ id }: { id: InvoiceId }) {
  const { data: invoice, error, refetch } = useInvoiceQuery(id);
  const company = useCompaniesQuery().data?.find((detail) => detail.id === invoice?.companyId)?.company;
  const heading = useRef<HTMLHeadingElement>(null);
  useTitle(invoice ? nameOf(invoice) : "Invoice", company?.name);
  // An invoice that was shown stays when it cannot be read again, and with it a form that is being filled in.
  if (!invoice) return error ? <Trouble error={error} retry={refetch} /> : <Loading />;
  const { summary, content, pendingEdit, recognition } = invoice;
  return (
    <InCurrencyOf companyId={invoice.companyId}>
      <BackToList companyId={invoice.companyId} />
      <Heading title={nameOf(invoice)} titleRef={heading} label={<StatusBadge status={summary.status} />} about={about(invoice)} />
      {company && <Actions invoice={invoice} jurisdiction={company.jurisdiction} onSaved={() => heading.current?.focus()} />}
      <Stack>
        {pendingEdit && <PendingEdit from={content} to={pendingEdit} />}
        <WhatWasSold invoice={invoice} />
        <SimpleGrid cols={{ base: 1, md: 2 }}>
          {company && <WhereItCounts recognition={recognition} status={summary.status} companyId={invoice.companyId} jurisdiction={company.jurisdiction} />}
          <WhatHappened invoice={invoice} />
        </SimpleGrid>
      </Stack>
    </InCurrencyOf>
  );
}

const nameOf = ({ summary }: InvoiceDetail) => (summary.number ? `Invoice ${summary.number}` : "Draft invoice");

const about = ({ content: { customer }, summary: { issuedOn, dueOn } }: InvoiceDetail) =>
  [`${customer.name}, ${customer.region}`, issuedOn && `Issued ${date(issuedOn)}`, dueOn && `Due ${date(dueOn)}`].filter(Boolean).join(" · ");

/** With the filters that the list had. */
function BackToList({ companyId }: { companyId: CompanyId }) {
  const state = useLocation().state as { list?: string } | null;
  return (
    <Anchor component={Link} to={invoicesOf(companyId) + (state?.list ?? "")} size="sm" c="dimmed" display="inline-block" mb="xs">
      <IconArrowLeft size={14} aria-hidden style={{ verticalAlign: "-2px", marginRight: 4 }} />
      All invoices
    </Anchor>
  );
}

function PendingEdit({ from, to }: { from: InvoiceContent; to: InvoiceContent }) {
  const { exact } = useMoney();
  return <Notice>The customer has not received this edit yet: {exact(netTotal(to))} without tax, in place of {exact(netTotal(from))}.</Notice>;
}

const netTotal = (content: InvoiceContent) => content.lines.reduce((total, lineItem) => total + lineItem.net, 0);

function WhatWasSold({ invoice: { summary, content, taxes } }: { invoice: InvoiceDetail }) {
  const { exact } = useMoney();
  const isDraft = summary.number === null;
  return (
    <Section title="What was sold">
      <Text c="dimmed" size="sm">
        {content.work.from === content.work.to
          ? `Work on ${date(content.work.from)}`
          : `Work from ${date(content.work.from)} to ${date(content.work.to)}`}
      </Text>
      <DataTable columns={["Description", { number: "Price" }, "Tax", { number: "Rate" }, { number: "Amount" }, "Rule"]}>
        <Table.Tbody>
          {content.lines.map((lineItem, index) => (
            <LineItemRows key={index} lineItem={lineItem} taxes={taxes[index] ?? []} />
          ))}
        </Table.Tbody>
        <Table.Tfoot>
          <Table.Tr>
            <Table.Th scope="row">Total</Table.Th>
            <NumberCell>{exact(summary.netTotal)}</NumberCell>
            {isDraft ? (
              <Table.Td colSpan={4} />
            ) : (
              <>
                <Table.Td colSpan={2} />
                <NumberCell>{exact(summary.salesTaxTotal)}</NumberCell>
                <Table.Td />
              </>
            )}
          </Table.Tr>
        </Table.Tfoot>
      </DataTable>
      <Text mt="sm">
        {isDraft
          ? `Without tax: ${exact(summary.netTotal)}. Tax is added when the invoice is issued.`
          : `With tax: ${exact(summary.grossTotal)}. Left to settle: ${exact(summary.outstanding)}.`}
      </Text>
    </Section>
  );
}

/** One row for each tax. The line item itself is only named in the first. */
function LineItemRows({ lineItem, taxes: [first, ...others] }: { lineItem: LineItem; taxes: LineTax[] }) {
  const { exact } = useMoney();
  const rows = others.length + 1;
  return (
    <>
      <Table.Tr>
        <Table.Td rowSpan={rows}><LongText>{lineItem.description}</LongText></Table.Td>
        <NumberCell rowSpan={rows}>{exact(lineItem.net)}</NumberCell>
        {first ? <TaxCells tax={first} /> : <Table.Td colSpan={4}>Decided when it is issued</Table.Td>}
      </Table.Tr>
      {others.map((tax) => (
        <Table.Tr key={tax.name} data-continues>
          <TaxCells tax={tax} />
        </Table.Tr>
      ))}
    </>
  );
}

function TaxCells({ tax }: { tax: LineTax }) {
  const { exact } = useMoney();
  return (
    <>
      <Table.Td>{tax.name}</Table.Td>
      <NumberCell>{percent(tax.basisPoints)}</NumberCell>
      <NumberCell>{exact(tax.amount)}</NumberCell>
      <Table.Td>
        <Source citation={tax.citation} />
      </Table.Td>
    </>
  );
}

function WhereItCounts({ recognition, status, companyId, jurisdiction }: { recognition: RecognitionByMethod | null; status: Status; companyId: CompanyId; jurisdiction: Jurisdiction }) {
  const covered = useRulesQuery(jurisdiction).data?.map((rules) => rules.year) ?? [];
  return (
    <Section title="Where it counts">
      {recognition ? (
        <Table verticalSpacing="sm" horizontalSpacing={0}>
          <Table.Tbody>
            <Counted name="Cash" byYear={recognition.cash} companyId={companyId} covered={covered} />
            <Counted name="Accrual" byYear={recognition.accrual} companyId={companyId} covered={covered} />
          </Table.Tbody>
        </Table>
      ) : (
        <Text>Nowhere. {status === "Void" ? "This invoice is void." : "Only issued invoices count."}</Text>
      )}
    </Section>
  );
}

/** There is only a report to go to for the years covered by rules. */
function Counted({ name, byYear, companyId, covered }: { name: string; byYear: RecognitionByYear; companyId: CompanyId; covered: number[] }) {
  const { exact } = useMoney();
  return (
    <Table.Tr>
      <Table.Th scope="row" fw={450} style={{ verticalAlign: "top" }}>{name}</Table.Th>
      <Table.Td>
        {byYear.years.map(({ year, amount }) => (
          <div key={year}>
            {exact(amount)} in {covered.includes(year) ? <Anchor inherit underline="always" component={Link} to={`/companies/${companyId}/revenue/${year}`}>{year}</Anchor> : year}
          </div>
        ))}
        {byYear.awaitingPayment !== 0 && <div>{exact(byYear.awaitingPayment)} when it is paid</div>}
        {byYear.years.length === 0 && byYear.awaitingPayment === 0 && "Nothing is left to count."}
      </Table.Td>
    </Table.Tr>
  );
}

function WhatHappened({ invoice: { activity } }: { invoice: InvoiceDetail }) {
  const { exact } = useMoney();
  return (
    <Section title="What happened">
      <Timeline role="list" active={activity.length} bulletSize={12} lineWidth={2} styles={{ itemTitle: { fontWeight: 450, fontSize: "var(--mantine-font-size-sm)" } }}>
        {activity.map((detail, index) => (
          <Timeline.Item key={index} role="listitem" title={activities[detail.kind] + (detail.amount === null ? "" : ` ${exact(detail.amount)}`)}>
            <Text size="sm" c="dimmed">
              <time dateTime={detail.on}>{date(detail.on)}</time>
              {detail.note && ` · ${detail.note}`}
            </Text>
          </Timeline.Item>
        ))}
      </Timeline>
    </Section>
  );
}
