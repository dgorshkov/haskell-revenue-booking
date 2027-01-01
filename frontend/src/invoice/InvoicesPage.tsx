import { Anchor, Button, EmptyState, Group, SimpleGrid, Table, Text, TextInput, UnstyledButton } from "@mantine/core";
import { IconFileInvoice, IconSearch } from "@tabler/icons-react";
import { useState } from "react";
import { Link, useLocation, useSearchParams } from "react-router";
import { useCompaniesQuery, useInvoicesQuery } from "../api/api";
import type { CompanyId, InvoiceListItem, Status } from "../api/types";
import { date, yearOf } from "../format";
import { useMoney } from "../money";
import { useTitle } from "../title";
import { Choice, DataTable, Fields, Heading, Loading, LongText, NumberCell, Trouble } from "../ui";
import { GenerateYear } from "./GenerateYear";
import classes from "./InvoicesPage.module.css";
import { StatusBadge } from "./StatusBadge";
import { statuses } from "./words";

const pageSize = 50;

/** What a status was called in links that somebody may have kept. */
const formerNames: Partial<Record<string, Status>> = { NotSent: "Draft", PartlyPaid: "PartlySettled", Cancelled: "Void" };

export function InvoicesPage({ id }: { id: CompanyId }) {
  const company = useCompaniesQuery().data?.find((detail) => detail.id === id)?.company;
  const invoices = useInvoicesQuery(id);
  useTitle("Invoices", company?.name);
  return (
    <>
      <Heading title="Invoices">{company && <GenerateYear key={id} id={id} startedIn={company.startedIn} />}</Heading>
      {invoices.error ? (
        <Trouble error={invoices.error} retry={invoices.refetch} />
      ) : !invoices.currentData ? (
        <Loading />
      ) : invoices.currentData.length === 0 ? (
        <EmptyState icon={<IconFileInvoice />} title="There are no invoices yet." />
      ) : (
        <InvoiceList invoices={invoices.currentData} />
      )}
    </>
  );
}

function InvoiceList({ invoices }: { invoices: InvoiceListItem[] }) {
  const [search, setSearch] = useSearchParams();
  const size = Math.max(pageSize, Number(search.get("rows")) || 0);
  const year = search.get("year") ?? "";
  const wanted = search.get("status") ?? "";
  const status = formerNames[wanted] ?? wanted;
  const text = search.get("text") ?? "";
  const filter = (name: string, value: string) => {
    setSearch(
      (now) => {
        if (value) now.set(name, value);
        else now.delete(name);
        if (name !== "rows") now.delete("rows");
        return now;
      },
      { replace: true },
    );
  };

  const years = [...new Set(invoices.flatMap(({ summary }) => (summary.issuedOn ? [yearOf(summary.issuedOn)] : [])))];
  const ofAnyStatus = invoices
    .filter(({ summary }) => !year || summary.issuedOn?.startsWith(year))
    .filter(({ summary }) => `${summary.customer} ${summary.number ?? "draft"}`.toLowerCase().includes(text.trim().toLowerCase()));
  const matching = ofAnyStatus.filter(({ summary }) => !status || summary.status === status).sort(draftsThenNewest);

  return (
    <section aria-label="Invoices">
      <OpenByStatus invoices={ofAnyStatus} chosen={status} choose={(next) => { filter("status", next); }} />
      <Fields>
        <Choice
          label="Year"
          options={[{ value: "", label: "All years" }, ...years.sort((a, b) => b - a).map(String)]}
          value={year}
          change={(next) => { filter("year", next); }}
        />
        <Choice
          label="Status"
          options={[{ value: "", label: "Any status" }, ...Object.entries(statuses).map(([value, label]) => ({ value, label }))]}
          value={status}
          change={(next) => { filter("status", next); }}
        />
        <SearchBox text={text} change={(next) => { filter("text", next); }} />
      </Fields>
      {matching.length === 0 ? (
        <EmptyState icon={<IconSearch />} title="No invoice matches." mt="xl">
          <EmptyState.Actions>
            <Button variant="default" onClick={() => { setSearch({}, { replace: true }); }}>Clear the filters</Button>
          </EmptyState.Actions>
        </EmptyState>
      ) : (
        <>
          <Text c="dimmed" size="sm" role="status" mt="lg" mb="xs">{count(matching.length)}</Text>
          <InvoiceTable invoices={matching.slice(0, size)} />
          {matching.length > size && (
            <Button variant="default" mt="md" onClick={() => { filter("rows", String(size + pageSize)); }}>Show more</Button>
          )}
        </>
      )}
    </section>
  );
}

const count = (invoices: number) => (invoices === 1 ? "1 invoice" : `${invoices} invoices`);

const open = ["Overdue", "Unpaid", "PartlySettled", "Draft"] as const satisfies Status[];

/** What is still to be done, and a shortcut to the filter for it. */
function OpenByStatus({ invoices, chosen, choose }: { invoices: InvoiceListItem[]; chosen: string; choose: (status: string) => void }) {
  const { whole } = useMoney();
  return (
    <SimpleGrid cols={{ base: 2, md: 4 }} spacing="md" mb="lg">
      {open.map((status) => {
        const these = invoices.filter(({ summary }) => summary.status === status);
        const left = whole(these.reduce((total, { summary }) => total + summary.outstanding, 0));
        const isDraft = status === "Draft";
        return (
          <UnstyledButton
            key={status}
            className={classes.card}
            aria-pressed={chosen === status}
            data-urgent={status === "Overdue" && these.length > 0}
            onClick={() => { choose(chosen === status ? "" : status); }}
          >
            <span>{isDraft ? "Drafts" : statuses[status]}</span>
            <span className={classes.amount}>{left}</span>
            <span className={classes.count}>{these.length === 0 ? "None" : count(these.length) + (isDraft ? ", without tax" : "")}</span>
          </UnstyledButton>
        );
      })}
    </SimpleGrid>
  );
}

/**
 * The address follows a moment later than the keys. So while somebody types, the box shows what
 * was typed, and only after that what the address says.
 */
function SearchBox({ text, change }: { text: string; change: (text: string) => void }) {
  const [typed, setTyped] = useState<string>();
  return (
    <TextInput
      label="Customer or number"
      type="search"
      value={typed ?? text}
      onChange={(event) => {
        setTyped(event.target.value);
        change(event.target.value);
      }}
      onBlur={() => { setTyped(undefined); }}
    />
  );
}

function InvoiceTable({ invoices }: { invoices: InvoiceListItem[] }) {
  const { exact } = useMoney();
  const { search } = useLocation();
  return (
    <DataTable columns={["Invoice", "Customer", "Issued", "Due", { number: "Total with tax" }, { number: "Left to settle" }, "Status"]}>
      <Table.Tbody>
        {invoices.map(({ id, summary }) => (
          <Table.Tr key={id}>
            <Table.Td><Anchor inherit component={Link} to={`/invoices/${id}`} state={{ list: search }}>{summary.number ?? "Draft"}</Anchor></Table.Td>
            <Table.Td><LongText>{summary.customer}</LongText></Table.Td>
            <Table.Td>{summary.issuedOn ? date(summary.issuedOn) : "–"}</Table.Td>
            <Table.Td>{summary.dueOn ? date(summary.dueOn) : "–"}</Table.Td>
            <NumberCell>{summary.number === null ? `${exact(summary.netTotal)} + tax` : exact(summary.grossTotal)}</NumberCell>
            <NumberCell>{summary.number === null || summary.outstanding === 0 ? "–" : exact(summary.outstanding)}</NumberCell>
            <Table.Td>
              <Group gap="xs" wrap="nowrap">
                <StatusBadge status={summary.status} />
                {summary.hasPendingEdit && <Text component="span" size="xs" c="dimmed">Pending edit</Text>}
              </Group>
            </Table.Td>
          </Table.Tr>
        ))}
      </Table.Tbody>
    </DataTable>
  );
}

const lastDay = "9999-12-31";
const draftsThenNewest = (a: InvoiceListItem, b: InvoiceListItem) =>
  (b.summary.issuedOn ?? lastDay).localeCompare(a.summary.issuedOn ?? lastDay) || b.id - a.id;
