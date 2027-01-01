import { Link } from "react-router";
import classes from "./YearLinks.module.css";

export function YearLinks({ years, chosen, pageOf }: { years: number[]; chosen: number; pageOf: (year: number) => string }) {
  return (
    <nav aria-label="Year" className={classes.years}>
      {years.map((year) => (
        <Link key={year} to={pageOf(year)} aria-current={year === chosen ? "page" : undefined}>
          {year}
        </Link>
      ))}
    </nav>
  );
}
