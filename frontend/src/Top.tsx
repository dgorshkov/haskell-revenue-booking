import type { ReactNode } from "react";
import { Link, useLocation, useNavigate } from "react-router";
import { useCompaniesQuery } from "./api/api";
import type { Company, CompanyEntry, CompanyId } from "./api/types";
import { thisYear } from "./format";

/** The last finished year says more than one that has just begun. */
export const firstYearToShow = (company: Company) => Math.max(company.startedIn, thisYear() - 1);

interface Props {
  company: CompanyId | undefined;
  /** The same kind of page for another company. */
  pageOf: (entry: CompanyEntry) => string;
  children?: ReactNode;
}

/** The bar at the top of every page. */
export function Top({ company, pageOf, children }: Props) {
  const companies = useCompaniesQuery();
  const navigate = useNavigate();
  const { pathname } = useLocation();
  const here = (page: string) => (pathname.includes(`/${page}`) ? "page" : undefined);
  const chosen = companies.data?.find((entry) => entry.id === company);
  return (
    <header className="top">
      <div className="top-inner">
        <strong className="brand">Revenue booking</strong>
        {chosen && (
          <nav aria-label="Pages">
            <Link to={`/companies/${chosen.id}/revenue/${firstYearToShow(chosen.company)}`} aria-current={here("revenue")}>Revenue</Link>
            <Link to={`/companies/${chosen.id}/invoices`} aria-current={here("invoices")}>Invoices</Link>
            <Link to={`/companies/${chosen.id}/rules/${firstYearToShow(chosen.company)}`} aria-current={here("rules")}>Rules</Link>
          </nav>
        )}
        {companies.data && (
          <label>
            Company
            <select
              value={chosen?.id ?? ""}
              onChange={(event) => {
                const next = companies.data?.find((entry) => entry.id === Number(event.target.value));
                if (next) void navigate(pageOf(next));
              }}
            >
              {!chosen && <option value="" />}
              {companies.data.map((entry) => (
                <option key={entry.id} value={entry.id}>
                  {entry.company.name}
                </option>
              ))}
            </select>
          </label>
        )}
        {children}
      </div>
    </header>
  );
}
