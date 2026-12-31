import { createContext, useContext, type ReactNode } from "react";
import { useCompaniesQuery } from "./api/api";
import type { CompanyId } from "./api/types";
import { moneyIn } from "./format";

const Currency = createContext<string | undefined>(undefined);

/** Everything inside shows money in the currency of this company. */
export function InCurrencyOf({ company, children }: { company: CompanyId | undefined; children: ReactNode }) {
  const currency = useCompaniesQuery().data?.find((entry) => entry.id === company)?.currency;
  return <Currency value={currency}>{children}</Currency>;
}

/** Writes money in the currency of the company on the page. */
export const useMoney = () => moneyIn(useContext(Currency));
