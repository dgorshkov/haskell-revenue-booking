import { useState, type ReactNode } from "react";
import { Link, useSearchParams } from "react-router";
import { useCompaniesQuery, useOverviewQuery, useReportQuery } from "../api/api";
import type { CompanyId, Day, Report } from "../api/types";
import { RuleChanges } from "../rules/RuleChanges";
import { Top } from "../Top";
import { date, isDay, thisYear, today, yearOf } from "../format";
import { useMoney } from "../money";
import { Loading, Section, Trouble } from "../ui";
import { YearLinks } from "../YearLinks";
import { ChangeOfMethod } from "./ChangeOfMethod";
import { CrossingInvoices } from "./CrossingInvoices";
import { MethodComparison } from "./MethodComparison";
import { Months } from "./Months";
import { WhyThisMethod } from "./WhyThisMethod";

interface Props {
  id: CompanyId;
  year: number;
}

export function RevenuePage({ id, year }: Props) {
  const [search, setSearch] = useSearchParams();
  const wanted = search.get("asOf");
  const asOf = wanted && isDay(wanted) ? wanted : undefined;
  const pageOf = (company: CompanyId, inYear: number) =>
    `/companies/${company}/revenue/${inYear}${asOf ? `?asOf=${asOf}` : ""}`;
  const setAsOf = (day: string | undefined) => { setSearch(day ? { asOf: day } : {}, { replace: true }); };
  return (
    <>
      <Top title={`Revenue ${year}`} company={id} pageOf={(next) => pageOf(next.id, Math.max(year, next.company.startedIn))}>
        <AsItStood asOf={asOf} change={setAsOf} />
      </Top>
      {/* While a year loads, the one before it stays. With the key, another company starts empty. */}
      <Revenue key={id} id={id} year={year} asOf={asOf} pageOf={pageOf} backToToday={() => { setAsOf(undefined); }} />
    </>
  );
}

interface RevenueProps extends Props {
  asOf: Day | undefined;
  pageOf: (company: CompanyId, year: number) => string;
  backToToday: () => void;
}

function Revenue({ id, year, asOf, pageOf, backToToday }: RevenueProps) {
  const companies = useCompaniesQuery();
  const lastStarted = asOf ? yearOf(asOf) : Infinity;
  const report = useReportQuery({ company: id, year, asOf }, { skip: year > lastStarted });
  const overview = useOverviewQuery({ company: id });
  const years = (overview.data ?? []).map((row) => row.year).filter((next) => next <= lastStarted);
  const chosen = companies.data?.find((entry) => entry.id === id);
  const unfinished = !report.error && year <= lastStarted && !isOver(year, asOf);

  return (
    <main className="page" aria-busy={report.isFetching}>
      {!companies.isLoading && <h1>{chosen?.company.name ?? "Revenue"}</h1>}
      {chosen && <p className="about">{chosen.company.about}</p>}
      <YearLinks years={years} chosen={year} pageOf={(next) => pageOf(id, next)} />
      {unfinished && (
        <p className="quiet">
          {year} {asOf ? "was" : "is"} not over yet. The figures are for the whole year, as far as it {asOf ? "was" : "is"} known, and{" "}
          {asOf ? "could" : "can"} still change.
        </p>
      )}
      {asOf && (
        <p className="notice">
          As it stood on {date(asOf)}. Anything entered later is left out.{" "}
          <button type="button" className="link" onClick={backToToday}>
            Back to today
          </button>
        </p>
      )}
      {asOf && year > lastStarted ? (
        <p>
          {year} had not started on {date(asOf)}, so there is no report for it.{" "}
          {years.includes(lastStarted) && <Link to={pageOf(id, lastStarted)}>See {lastStarted}</Link>}
        </p>
      ) : report.error ? (
        <Trouble error={report.error} retry={report.refetch} />
      ) : report.data ? (
        <ReportView key={`${id}-${report.data.year}`} report={report.data} jurisdiction={chosen?.company.jurisdiction}>
          <MethodComparison company={id} year={year} pageOf={pageOf} earlier={asOf !== undefined} />
        </ReportView>
      ) : (
        <Loading />
      )}
    </main>
  );
}

/** A chosen day is taken at its end, so a year is over on its last day. */
const isOver = (year: number, asOf: Day | undefined) => (asOf ? asOf >= `${year}-12-31` : year < thisYear());

function ReportView({ report, jurisdiction, children }: { report: Report; jurisdiction: string | undefined; children: ReactNode }) {
  return (
    <>
      <div className="two">
        <Totals report={report} />
        <WhyThisMethod decision={report.decision} year={report.year} />
      </div>
      <ChangeOfMethod report={report} />
      {children}
      {jurisdiction && <RuleChanges jurisdiction={jurisdiction} year={report.year} />}
      <Months report={report} />
      <CrossingInvoices report={report} />
    </>
  );
}

function Totals({ report: { year, totals } }: { report: Report }) {
  const { whole } = useMoney();
  return (
    <Section title={`Revenue in ${year}`} className="totals">
      <p className="hero">{whole(totals.revenue)}</p>
      <dl>
        <div>
          <dt>Sales</dt>
          <dd>{whole(totals.sales)}</dd>
        </div>
        <div>
          <dt>Adjustment for a change of method</dt>
          <dd>{whole(totals.adjustment)}</dd>
        </div>
        <div className="apart">
          <dt>Sales tax charged, which is not revenue</dt>
          <dd>{whole(totals.salesTax)}</dd>
        </div>
      </dl>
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
  return (
    <label>
      As it stood on
      <input type="date" value={shown} max={today()} onChange={(event) => { typed(event.target.value); }} />
    </label>
  );
}
