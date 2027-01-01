import type { CompanyEntry, CompanyId } from "./api/types";
import { thisYear } from "./format";

export const wholeNumber = (text: string | undefined) => (text && /^\d+$/.test(text) ? Number(text) : undefined);

/** The last finished year says more than one that has just begun. */
const firstYearToShow = ({ company }: CompanyEntry) => Math.max(company.startedIn, thisYear() - 1);

export const revenueOf = (entry: CompanyEntry, year = firstYearToShow(entry)) => `/companies/${entry.id}/revenue/${Math.max(year, entry.company.startedIn)}`;
export const rulesOf = (entry: CompanyEntry, year = firstYearToShow(entry)) => `/companies/${entry.id}/rules/${year}`;
export const invoicesOf = (id: CompanyId) => `/companies/${id}/invoices`;
export const newInvoiceOf = (id: CompanyId) => `/companies/${id}/invoices/new`;

/** The same kind of page for another company. */
export function samePageOf(entry: CompanyEntry, { pathname, search }: { pathname: string; search: string }) {
  const [, top, , page, rest] = pathname.split("/");
  if (top === "invoices") return invoicesOf(entry.id);
  if (page === "invoices") return rest === "new" ? newInvoiceOf(entry.id) : invoicesOf(entry.id);
  if (page === "rules") return rulesOf(entry, wholeNumber(rest));
  return revenueOf(entry, wholeNumber(rest)) + (page === "revenue" ? search : "");
}
