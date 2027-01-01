import { Anchor, DataList, Group, SimpleGrid, Stack, Text, TextInput } from "@mantine/core";
import { useState, type ReactNode } from "react";
import { Link, useSearchParams } from "react-router";
import { useCompaniesQuery, useOverviewQuery, useReportQuery } from "../api/api";
import type { CompanyId, Day, Report } from "../api/types";
import { date, isDay, thisYear, today, yearOf } from "../format";
import { useMoney } from "../money";
import { RuleChanges } from "../rules/RuleChanges";
import { useTitle } from "../title";
import { Heading, Loading, Notice, Section, Trouble } from "../ui";
import { YearLinks } from "../YearLinks";
import { CrossYearInvoices } from "./CrossYearInvoices";
import { MethodChange } from "./MethodChange";
import { MethodComparison } from "./MethodComparison";
import { Months } from "./Months";
import classes from "./RevenuePage.module.css";
import { WhyThisMethod } from "./WhyThisMethod";

interface Props {
  id: CompanyId;
  year: number;
}

/** While a year loads, the one before it stays. With the key, another company starts empty. */
export const RevenuePage = ({ id, year }: Props) => <Revenue key={id} id={id} year={year} />;

function Revenue({ id, year }: Props) {
  const [search, setSearch] = useSearchParams();
  const wanted = search.get("asOf");
  const asOf = wanted && isDay(wanted) ? wanted : undefined;
  const pageOf = (companyId: CompanyId, inYear: number) =>
    `/companies/${companyId}/revenue/${inYear}${asOf ? `?asOf=${asOf}` : ""}`;
  const setAsOf = (day: string | undefined) => { setSearch(day ? { asOf: day } : {}, { replace: true }); };

  const companies = useCompaniesQuery();
  const lastStarted = asOf ? yearOf(asOf) : Infinity;
  const report = useReportQuery({ companyId: id, year, asOf }, { skip: year > lastStarted });
  const overview = useOverviewQuery({ companyId: id });
  const years = (overview.data ?? []).map((row) => row.year).filter((next) => next <= lastStarted);
  const company = companies.data?.find((detail) => detail.id === id)?.company;
  const unfinished = !report.error && year <= lastStarted && !isOver(year, asOf);
  useTitle(`Revenue ${year}`, company?.name);

  return (
    <div className={classes.page} aria-busy={report.isFetching}>
      {!companies.isLoading && <Heading title={company?.name ?? "Revenue"} about={company?.about} />}
      <Group justify="space-between" align="end" mb="lg">
        <YearLinks years={years} chosen={year} pageOf={(next) => pageOf(id, next)} />
        <AsItStood asOf={asOf} change={setAsOf} />
      </Group>
      <Stack>
        {unfinished && (
          <Text c="dimmed" size="sm">
            {year} {asOf ? "was" : "is"} not over yet. The figures are for the whole year, as far as it {asOf ? "was" : "is"} known, and{" "}
            {asOf ? "could" : "can"} still change.
          </Text>
        )}
        {asOf && (
          <Notice>
            As it stood on {date(asOf)}. Anything entered later is left out.{" "}
            <Anchor inherit c="inherit" underline="always" component="button" type="button" onClick={() => { setAsOf(undefined); }}>Back to today</Anchor>
          </Notice>
        )}
        {asOf && year > lastStarted ? (
          <Text>
            {year} had not started on {date(asOf)}, so there is no report for it.{" "}
            {years.includes(lastStarted) && <Anchor inherit c="inherit" underline="always" component={Link} to={pageOf(id, lastStarted)}>See {lastStarted}</Anchor>}
          </Text>
        ) : report.error ? (
          <Trouble error={report.error} retry={report.refetch} />
        ) : report.data ? (
          <ReportView key={report.data.year} report={report.data} jurisdiction={company?.jurisdiction}>
            <MethodComparison companyId={id} year={year} pageOf={pageOf} earlier={asOf !== undefined} />
          </ReportView>
        ) : (
          <Loading />
        )}
      </Stack>
    </div>
  );
}

/** A chosen day is taken at its end, so a year is over on its last day. */
const isOver = (year: number, asOf: Day | undefined) => (asOf ? asOf >= `${year}-12-31` : year < thisYear());

function ReportView({ report, jurisdiction, children }: { report: Report; jurisdiction: string | undefined; children: ReactNode }) {
  return (
    <>
      <SimpleGrid cols={{ base: 1, md: 2 }}>
        <Totals report={report} />
        <WhyThisMethod decision={report.decision} year={report.year} />
      </SimpleGrid>
      <MethodChange report={report} />
      {children}
      {jurisdiction && <RuleChanges jurisdiction={jurisdiction} year={report.year} />}
      <Months report={report} />
      <CrossYearInvoices report={report} />
    </>
  );
}

function Totals({ report: { year, totals } }: { report: Report }) {
  const { whole } = useMoney();
  const rows = [
    ["Recognized from invoices", totals.fromInvoices],
    ["Recognized from a method change", totals.fromAdjustments],
    ["Sales tax charged, which is not revenue", totals.salesTax],
  ] as const;
  return (
    <Section title={`Revenue in ${year}`}>
      <Text className={classes.hero}>{whole(totals.revenue)}</Text>
      <DataList withDivider>
        {rows.map(([name, amount]) => (
          <DataList.Item key={name}>
            <DataList.ItemLabel flex={1}>{name}</DataList.ItemLabel>
            <DataList.ItemValue className={classes.amount}>{whole(amount)}</DataList.ItemValue>
          </DataList.Item>
        ))}
      </DataList>
    </Section>
  );
}

/** While a year is typed the browser reports the years 2, 20 and 202, so the page waits for four digits. */
function AsItStood({ asOf = "", change }: { asOf: string | undefined; change: (day: string) => void }) {
  const [shown, setShown] = useState(asOf);
  const [last, setLast] = useState(asOf);
  if (asOf !== last) {
    setLast(asOf);
    setShown(asOf);
  }
  const typed = (day: string) => {
    setShown(day);
    if (!day.startsWith("0")) change(day);
  };
  return <TextInput label="As it stood on" type="date" value={shown} max={today()} onChange={(event) => { typed(event.target.value); }} classNames={{ root: classes.asOf }} />;
}
