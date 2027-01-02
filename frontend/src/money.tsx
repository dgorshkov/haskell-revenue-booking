import { createContext, useContext, type ReactNode } from "react";
import type { CompanyId } from "./api/types";
import { moneyIn } from "./format";
import { useCompany } from "./useCompany";

const Currency = createContext<string | undefined>(undefined);

/** Everything inside shows money in the currency of this company. */
export function InCurrencyOf({ companyId, children }: { companyId: CompanyId | undefined; children: ReactNode }) {
  const currency = useCompany(companyId).currency;
  return <Currency value={currency}>{children}</Currency>;
}

/** Writes money in the currency of the company on the page. */
export const useMoney = () => moneyIn(useContext(Currency));
