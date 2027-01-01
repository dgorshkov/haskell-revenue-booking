import { Link } from "react-router";
import { useOverviewQuery } from "../api/api";
import type { CompanyId } from "../api/types";
import { capitalised, methodName } from "../format";
import { useMoney } from "../money";
import { Section, Trouble } from "../ui";

interface Row {
  year: number;
  cash: number;
  accrual: number;
  inForce: string;
}

interface Props {
  company: CompanyId;
  year: number;
  pageOf: (company: CompanyId, year: number) => string;
  /** The rest of the page shows an earlier date. */
  earlier: boolean;
}

/** What each year would show if the company had always used one method. */
export function MethodComparison({ company, year, pageOf, earlier }: Props) {
  const { whole } = useMoney();
  const actual = useOverviewQuery({ company });
  const cash = useOverviewQuery({ company, asIfAlways: "cash" });
  const accrual = useOverviewQuery({ company, asIfAlways: "accrual" });
  const failed = [actual, cash, accrual].find((query) => query.error);
  if (failed?.error) return <Trouble error={failed.error} retry={failed.refetch} />;
  if (!actual.data || !cash.data || !accrual.data) return null;

  const rows: Row[] = actual.data.map((row, index) => ({
    year: row.year,
    cash: cash.data?.[index]?.totals.revenue ?? 0,
    accrual: accrual.data?.[index]?.totals.revenue ?? 0,
    inForce: methodName(row.decision.method),
  }));

  return (
    <Section title="Cash and accrual side by side">
      <p className="quiet">
        Revenue if the company had always used one method.{" "}
        <span className="wide">Below each year: the method in force.</span>
        {earlier && " This part always uses everything known today."}
      </p>
      <Chart rows={rows} year={year} pageOf={(chosen) => pageOf(company, chosen)} />
      <details>
        <summary>Show as a table</summary>
        <div className="scroll" role="group" aria-label="Revenue by year" tabIndex={0}>
          <table>
            <thead>
              <tr>
                <th scope="col">Year</th>
                <th scope="col" className="number">Cash</th>
                <th scope="col" className="number">Accrual</th>
                <th scope="col">In force</th>
              </tr>
            </thead>
            <tbody>
              {rows.map((row) => (
                <tr key={row.year}>
                  <th scope="row">{row.year}</th>
                  <td className="number">{whole(row.cash)}</td>
                  <td className="number">{whole(row.accrual)}</td>
                  <td>{capitalised(row.inForce)}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </details>
    </Section>
  );
}

function Chart({ rows, year, pageOf }: { rows: Row[]; year: number; pageOf: (year: number) => string }) {
  const { whole, short } = useMoney();
  const values = rows.flatMap((row) => [row.cash, row.accrual]);
  const ticks = axis(Math.min(0, ...values), Math.max(0, ...values));
  const bottom = ticks[0] ?? 0;
  const span = (ticks.at(-1) ?? 1) - bottom || 1;
  const height = (value: number) => ((value - bottom) / span) * 100;

  const bar = (value: number) => ({
    bottom: `${height(Math.min(0, value))}%`,
    height: `${(Math.abs(value) / span) * 100}%`,
  });

  return (
    <div className="chart">
      <ul className="legend" aria-hidden="true">
        <li><span className="swatch cash" /> Cash</li>
        <li><span className="swatch accrual" /> Accrual</li>
      </ul>
      <div className="plot">
        <div className="grid" aria-hidden="true">
          {ticks.map((tick) => (
            <div key={tick} className={tick === 0 ? "line base" : "line"} style={{ bottom: `${height(tick)}%` }}>
              <span>{short(tick)}</span>
            </div>
          ))}
        </div>
        {rows.map((row) => (
          <Link
            key={row.year}
            className="column"
            to={pageOf(row.year)}
            aria-current={row.year === year ? "page" : undefined}
            aria-label={`${row.year} ${capitalised(row.inForce)} in force: cash ${whole(row.cash)}, accrual ${whole(row.accrual)}`}
          >
            <span className="bars">
              <span className="bar cash" data-negative={row.cash < 0} style={bar(row.cash)} />
              <span className="bar accrual" data-negative={row.accrual < 0} style={bar(row.accrual)} />
            </span>
            <span className="name">
              <span>
                <span className="wide">{Math.floor(row.year / 100)}</span>
                {String(row.year).slice(-2)}
              </span>{" "}
              <small className="wide">{capitalised(row.inForce)}</small>
            </span>
            <span className="tip">
              <strong>{row.year}</strong>
              <span><span className="swatch cash" /> Cash <b>{whole(row.cash)}</b></span>
              <span><span className="swatch accrual" /> Accrual <b>{whole(row.accrual)}</b></span>
            </span>
          </Link>
        ))}
      </div>
    </div>
  );
}

/** About four round numbers that cover the range. */
function axis(low: number, high: number): number[] {
  const rough = (high - low) / 4 || 1;
  const size = 10 ** Math.floor(Math.log10(rough));
  const step = ([1, 2, 5, 10].find((n) => n * size >= rough) ?? 10) * size;
  const first = Math.floor(low / step);
  const last = Math.max(first + 1, Math.ceil(high / step));
  return Array.from({ length: last - first + 1 }, (_, index) => (first + index) * step);
}
