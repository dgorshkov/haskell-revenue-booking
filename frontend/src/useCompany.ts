import { useCompaniesQuery } from "./api/api";
import type { CompanyId } from "./api/types";

/** One company and its currency. Both are undefined while the companies load, and when there is no such company. */
export function useCompany(id: CompanyId | undefined) {
  const { data, isLoading, error, refetch } = useCompaniesQuery();
  const found = data?.find((candidate) => candidate.id === id);
  return { company: found?.company, currency: found?.currency, isLoading, error, refetch };
}
