import { Accordion, Alert, Anchor, Button, Center, Group, Loader, NativeSelect, Paper, Stack, Table, Text, TextInput, Title, type NativeSelectProps } from "@mantine/core";
import type { SerializedError } from "@reduxjs/toolkit";
import type { FetchBaseQueryError } from "@reduxjs/toolkit/query";
import { IconAlertCircle, IconArrowUpRight, IconInfoCircle } from "@tabler/icons-react";
import { useId, type ReactNode, type Ref } from "react";
import type { Citation, Problem } from "./api/types";
import { moneyPattern, today } from "./format";
import classes from "./ui.module.css";

interface HeadingProps {
  title: string;
  about?: ReactNode;
  /** To move the keyboard here. */
  titleRef?: Ref<HTMLHeadingElement>;
  /** Next to the title. */
  label?: ReactNode;
  /** On the other side. */
  children?: ReactNode;
}

/** What a page begins with. */
export function Heading({ title, about, titleRef, label, children }: HeadingProps) {
  return (
    <Group justify="space-between" align="end" gap="md" mb="lg">
      <div className={classes.heading}>
        <Group gap="sm">
          <Title ref={titleRef} tabIndex={titleRef ? -1 : undefined}>{title}</Title>
          {label}
        </Group>
        {about && <Text c="dimmed">{about}</Text>}
      </div>
      {children}
    </Group>
  );
}

interface SectionProps {
  title: string;
  children: ReactNode;
  /** Opposite the title. */
  side?: ReactNode;
}

/** A titled part of a page. */
export function Section({ title, side, children }: SectionProps) {
  const heading = useId();
  return (
    <Paper component="section" aria-labelledby={heading} withBorder radius="lg" p={{ base: "md", sm: "lg" }} className={classes.section}>
      <Group justify="space-between" mb="sm">
        <Title order={2} id={heading}>{title}</Title>
        {side}
      </Group>
      {children}
    </Paper>
  );
}

export function Source({ citation }: { citation: Citation }) {
  return (
    <Anchor href={citation.url} target="_blank" rel="noreferrer" size="sm" underline="always">
      {citation.label}
      <IconArrowUpRight size={14} aria-hidden style={{ verticalAlign: "-2px", marginLeft: 2 }} />
    </Anchor>
  );
}

export function Loading() {
  return (
    <Center role="status" p="xl" c="dimmed">
      <Loader size="xs" mr="sm" /> Loading…
    </Center>
  );
}

/** Something to know about the page, that is not a problem. */
export function Notice({ children }: { children: ReactNode }) {
  return (
    <Alert role="note" variant="light" icon={<IconInfoCircle />}>
      {children}
    </Alert>
  );
}

/** Columns of numbers have `numeric` cells. On a narrow screen the table moves sideways, and not the page. */
export function DataTable({ columns, children }: { columns: (string | { number: string })[]; children: ReactNode }) {
  return (
    <Table.ScrollContainer minWidth={0} type="native">
      <Table className={classes.table} verticalSpacing={10}>
        <Table.Thead>
          <Table.Tr>
            {columns.map((column) =>
              typeof column === "string" ? (
                <Table.Th key={column} scope="col">{column}</Table.Th>
              ) : (
                <Table.Th key={column.number} scope="col" className={classes.number}>{column.number}</Table.Th>
              ),
            )}
          </Table.Tr>
        </Table.Thead>
        {children}
      </Table>
    </Table.ScrollContainer>
  );
}

/** What somebody typed, in a table. It can be long, and then takes several lines. */
export const LongText = ({ children }: { children: string }) => <div className={classes.long}>{children}</div>;

export function NumberCell({ children, rowSpan }: { children?: ReactNode; rowSpan?: number }) {
  return <Table.Td className={classes.number} rowSpan={rowSpan}>{children}</Table.Td>;
}

/** Rows that open, one at a time. Without a transition, only what is open is drawn: there can be a lot behind a row. */
export function OpeningRows({ children }: { children: ReactNode }) {
  return (
    <Accordion
      chevronPosition="left"
      keepMounted={false}
      transitionDuration={0}
      classNames={{ item: classes.rows, control: classes.rowControl, chevron: classes.rowChevron, label: classes.rowLabel }}
      styles={{ content: { padding: "4px 0 16px 27px" } }}
    >
      {children}
    </Accordion>
  );
}

/** A form with its buttons, and the reason when the server refuses it. */
export function Form({ title, submit, busy, error, onSubmit, onCancel, extra, children }: FormProps) {
  return (
    <form
      aria-label={title}
      onSubmit={(event) => {
        event.preventDefault();
        void onSubmit();
      }}
    >
      <Stack>
        {children}
        {error && <Alert color="red" icon={<IconAlertCircle />}>{messageOf(error)}</Alert>}
        <Group gap="xs">
          <Button type="submit" disabled={busy}>{submit}</Button>
          {onCancel && <Button variant="default" onClick={onCancel}>Cancel</Button>}
          {extra}
        </Group>
      </Stack>
    </form>
  );
}

interface FormProps {
  title: string;
  submit: string;
  busy: boolean;
  error: QueryError | undefined;
  onSubmit: () => unknown;
  onCancel?: () => void;
  /** Another button. */
  extra?: ReactNode;
  children: ReactNode;
}

export const Fields = ({ children }: { children: ReactNode }) => <div className={classes.fields}>{children}</div>;

interface InputProps {
  label: string;
  value: string;
  change: (value: string) => void;
  /** Where the keyboard goes when the form opens over the page. */
  first?: boolean;
}

/** Every field has to be filled in, so none is marked. */
const required = { required: true, withAsterisk: false };

export function MoneyField({ label, value, change }: InputProps) {
  return (
    <TextInput
      {...required}
      label={label}
      inputMode="decimal"
      pattern={moneyPattern}
      title="An amount like 1,234.50"
      value={value}
      onChange={(event) => { change(event.target.value); }}
    />
  );
}

/** The browser allows six digits for a year, unless the last day has four. */
const lastDay = "9999-12-31";

/** A day up to today, unless a later one makes sense. */
export function DayField({ label, value, change, first, later = false }: InputProps & { later?: boolean }) {
  return <TextInput {...required} data-autofocus={first} label={label} type="date" max={later ? lastDay : today()} value={value} onChange={(event) => { change(event.target.value); }} />;
}

export function TextField({ label, value, change, first }: InputProps) {
  return <TextInput {...required} data-autofocus={first} label={label} maxLength={500} value={value} onChange={(event) => { change(event.target.value); }} />;
}

export function CountField({ label, value, change, min }: InputProps & { min: number }) {
  return <TextInput {...required} label={label} type="number" min={min} value={value} onChange={(event) => { change(event.target.value); }} />;
}

export function Choice({ label, options, value, change, first }: InputProps & { options: NativeSelectProps["data"] }) {
  return <NativeSelect data-autofocus={first} label={label} data={options} value={value} onChange={(event) => { change(event.target.value); }} />;
}

export type QueryError = FetchBaseQueryError | SerializedError;

export function Trouble({ error, retry }: { error: QueryError; retry: () => unknown }) {
  return (
    <Alert color="red" icon={<IconAlertCircle />}>
      <Stack align="start" gap="sm">
        {messageOf(error)}
        <Button variant="default" size="xs" onClick={() => void retry()}>Try again</Button>
      </Stack>
    </Alert>
  );
}

export function messageOf(error: QueryError): string {
  if ("data" in error && isProblem(error.data)) return error.data.message;
  return "The server cannot be reached.";
}

const isProblem = (data: unknown): data is Problem => typeof data === "object" && data !== null && "message" in data;
