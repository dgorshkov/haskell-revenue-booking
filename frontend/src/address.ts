import type { CompanyDetail, CompanyId } from "./api/types";
import { thisYear } from "./format";

export const wholeNumber = (text: string | undefined) => (text && /^\d+$/.test(text) ? Number(text) : undefined);

/** The last finished year says more than one that has just begun. */
const firstYearToShow = ({ company }: CompanyDetail) => Math.max(company.startedIn, thisYear() - 1);

export const revenueOf = (detail: CompanyDetail, year = firstYearToShow(detail)) => `/companies/${detail.id}/revenue/${Math.max(year, detail.company.startedIn)}`;
export const rulesOf = (detail: CompanyDetail, year = firstYearToShow(detail)) => `/companies/${detail.id}/rules/${year}`;
export const invoicesOf = (id: CompanyId) => `/companies/${id}/invoices`;
export const newInvoiceOf = (id: CompanyId) => `/companies/${id}/invoices/new`;

/** The same kind of page for another company. */
export function samePageOf(detail: CompanyDetail, { pathname, search }: { pathname: string; search: string }) {
  const [, top, , page, rest] = pathname.split("/");
  if (top === "invoices") return invoicesOf(detail.id);
  if (page === "invoices") return rest === "new" ? newInvoiceOf(detail.id) : invoicesOf(detail.id);
  if (page === "rules") return rulesOf(detail, wholeNumber(rest));
  return revenueOf(detail, wholeNumber(rest)) + (page === "revenue" ? search : "");
}
