import type { ReactNode } from "react";
import { Link, useNavigate, useSearchParams } from "react-router";
import { useCompaniesQuery, useOverviewQuery, useReportQuery } from "../api/api";
import type { CompanyEntry, CompanyId, Report } from "../api/types";
import { date, dollars, isDay } from "../format";
import { Loading, Section, Trouble } from "../ui";
import { ChangeOfMethod } from "./ChangeOfMethod";
import { CrossingInvoices } from "./CrossingInvoices";
import { MethodComparison } from "./MethodComparison";
import { Months } from "./Months";
import { RuleChanges } from "./RuleChanges";
import { WhyThisMethod } from "./WhyThisMethod";

export function RevenuePage({ id, year }: { id: CompanyId; year: number }) {
  const [search, setSearch] = useSearchParams();
  const wanted = search.get("asOf");
  const asOf = wanted && isDay(wanted) ? wanted : undefined;
  const pageOf = (company: CompanyId, inYear: number) =>
    `/companies/${company}/revenue/${inYear}${asOf ? `?asOf=${asOf}` : ""}`;
  const companies = useCompaniesQuery();
  const report = useReportQuery({ company: id, year, asOf });
  const chosen = companies.data?.find((entry) => entry.id === id);

  return (
    <>
      <header className="top">
        <div className="top-inner">
          <strong className="brand">Revenue booking</strong>
          {companies.data && <CompanyChoice companies={companies.data} id={id} year={year} pageOf={pageOf} />}
          <AsItStood asOf={asOf} change={(day) => { setSearch(day ? { asOf: day } : {}, { replace: true }); }} />
        </div>
      </header>
      <main className="page" aria-busy={report.isFetching}>
        {chosen && <p className="about">{chosen.company.about}</p>}
        <YearChoice id={id} year={year} pageOf={pageOf} />
        {year >= new Date().getUTCFullYear() && <p className="quiet">{year} is not over yet, so these figures can still change.</p>}
        {asOf && (
          <p className="notice">
            As it stood on {date(asOf)}. Anything entered later is left out.{" "}
            <button type="button" className="link" onClick={() => { setSearch({}, { replace: true }); }}>
              Back to today
            </button>
          </p>
        )}
        {report.error ? (
          <Trouble error={report.error} retry={report.refetch} />
        ) : report.data ? (
          <ReportView key={`${id}-${report.data.year}`} report={report.data} jurisdiction={chosen?.company.jurisdiction}>
            <MethodComparison company={id} year={year} pageOf={pageOf} earlier={asOf !== undefined} />
          </ReportView>
        ) : (
          <Loading />
        )}
      </main>
    </>
  );
}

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
  return (
    <Section title={`Revenue in ${year}`} className="totals">
      <p className="hero">{dollars(totals.revenue)}</p>
      <dl>
        <div>
          <dt>Sales</dt>
          <dd>{dollars(totals.sales)}</dd>
        </div>
        <div>
          <dt>Adjustment for a change of method</dt>
          <dd>{dollars(totals.adjustment)}</dd>
        </div>
        <div className="apart">
          <dt>Sales tax charged, which is not revenue</dt>
          <dd>{dollars(totals.salesTax)}</dd>
        </div>
      </dl>
    </Section>
  );
}

type PageOf = (company: CompanyId, year: number) => string;

function CompanyChoice({ companies, id, year, pageOf }: { companies: CompanyEntry[]; id: CompanyId; year: number; pageOf: PageOf }) {
  const navigate = useNavigate();
  return (
    <label>
      Company
      <select
        value={id}
        onChange={(event) => {
          const next = companies.find((entry) => entry.id === Number(event.target.value));
          if (next) void navigate(pageOf(next.id, Math.max(year, next.company.startedIn)));
        }}
      >
        {companies.map((entry) => (
          <option key={entry.id} value={entry.id}>
            {entry.company.name}
          </option>
        ))}
      </select>
    </label>
  );
}

function AsItStood({ asOf, change }: { asOf: string | undefined; change: (day: string) => void }) {
  return (
    <label>
      As it stood on
      <input type="date" value={asOf ?? ""} max={new Date().toISOString().slice(0, 10)} onChange={(event) => { change(event.target.value); }} />
    </label>
  );
}

function YearChoice({ id, year, pageOf }: { id: CompanyId; year: number; pageOf: PageOf }) {
  const overview = useOverviewQuery({ company: id });
  return (
    <nav aria-label="Year" className="years">
      {overview.data?.map((row) => (
        <Link key={row.year} to={pageOf(id, row.year)} aria-current={row.year === year ? "page" : undefined}>
          {row.year}
        </Link>
      ))}
    </nav>
  );
}
