import { Anchor, SegmentedControl, Table, Text } from "@mantine/core";
import { useState } from "react";
import { Link } from "react-router";
import { useOverviewQuery } from "../api/api";
import type { CompanyId } from "../api/types";
import { capitalised, methodName } from "../format";
import { useMoney } from "../money";
import { DataTable, NumberCell, Section, Trouble } from "../ui";
import classes from "./MethodComparison.module.css";

interface Row {
  year: number;
  cash: number;
  accrual: number;
  inForce: string;
}

interface Props {
  companyId: CompanyId;
  year: number;
  pageOf: (companyId: CompanyId, year: number) => string;
  /** The rest of the page shows an earlier date. */
  earlier: boolean;
}

/** What each year would show if the company had always used one method. */
export function MethodComparison({ companyId, year, pageOf, earlier }: Props) {
  const [shown, setShown] = useState("Chart");
  const actual = useOverviewQuery({ companyId });
  const cash = useOverviewQuery({ companyId, asIfAlways: "cash" });
  const accrual = useOverviewQuery({ companyId, asIfAlways: "accrual" });
  const failed = [actual, cash, accrual].find((query) => query.error);
  if (failed?.error) return <Trouble error={failed.error} retry={failed.refetch} />;
  if (!actual.data || !cash.data || !accrual.data) return null;

  const rows: Row[] = actual.data.map((row, index) => ({
    year: row.year,
    cash: cash.data?.[index]?.totals.revenue ?? 0,
    accrual: accrual.data?.[index]?.totals.revenue ?? 0,
    inForce: methodName(row.decision.method),
  }));

  const view = { rows, year, pageOf: (chosen: number) => pageOf(companyId, chosen) };
  return (
    <Section
      title="Cash and accrual side by side"
      side={<SegmentedControl size="xs" aria-label="Show as" data={["Chart", "Table"]} value={shown} onChange={setShown} />}
    >
      <Text c="dimmed" size="sm">
        Revenue if the company had always used one method.{" "}
        {shown === "Chart" && <span className={classes.wide}>Below each year: the method in force.</span>}
        {earlier && " This part always uses everything known today."}
      </Text>
      {shown === "Chart" ? <Chart {...view} /> : <AsTable {...view} />}
    </Section>
  );
}

interface View {
  rows: Row[];
  year: number;
  pageOf: (year: number) => string;
}

function AsTable({ rows, year, pageOf }: View) {
  const { whole } = useMoney();
  return (
    <DataTable columns={["Year", { number: "Cash" }, { number: "Accrual" }, "In force"]}>
      <Table.Tbody>
        {rows.map((row) => (
          <Table.Tr key={row.year}>
            <Table.Th scope="row">
              <Anchor inherit component={Link} to={pageOf(row.year)} aria-current={row.year === year ? "page" : undefined}>{row.year}</Anchor>
            </Table.Th>
            <NumberCell>{whole(row.cash)}</NumberCell>
            <NumberCell>{whole(row.accrual)}</NumberCell>
            <Table.Td>{capitalised(row.inForce)}</Table.Td>
          </Table.Tr>
        ))}
      </Table.Tbody>
    </DataTable>
  );
}

function Chart({ rows, year, pageOf }: View) {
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
    <div>
      <ul className={classes.legend} aria-hidden="true">
        <li><span className={classes.swatch} data-method="cash" /> Cash</li>
        <li><span className={classes.swatch} data-method="accrual" /> Accrual</li>
      </ul>
      <div className={classes.plot}>
        <div className={classes.grid} aria-hidden="true">
          {ticks.map((tick) => (
            <div key={tick} className={classes.line} data-base={tick === 0} style={{ bottom: `${height(tick)}%` }}>
              <span>{short(tick)}</span>
            </div>
          ))}
        </div>
        {rows.map((row) => (
          <Link
            key={row.year}
            className={classes.column}
            to={pageOf(row.year)}
            aria-current={row.year === year ? "page" : undefined}
            aria-label={`${row.year} ${capitalised(row.inForce)} in force: cash ${whole(row.cash)}, accrual ${whole(row.accrual)}`}
          >
            <span className={classes.bars}>
              <span className={classes.bar} data-method="cash" data-negative={row.cash < 0} style={bar(row.cash)} />
              <span className={classes.bar} data-method="accrual" data-negative={row.accrual < 0} style={bar(row.accrual)} />
            </span>
            <span className={classes.name}>
              <span>
                <span className={classes.wide}>{Math.floor(row.year / 100)}</span>
                {String(row.year).slice(-2)}
              </span>{" "}
              <small className={classes.wide}>{capitalised(row.inForce)}</small>
            </span>
            <span className={classes.tip}>
              <strong>{row.year}</strong>
              <span><span className={classes.swatch} data-method="cash" /> Cash <b>{whole(row.cash)}</b></span>
              <span><span className={classes.swatch} data-method="accrual" /> Accrual <b>{whole(row.accrual)}</b></span>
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
