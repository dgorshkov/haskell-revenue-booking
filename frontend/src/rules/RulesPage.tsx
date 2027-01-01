import { Stack, Table } from "@mantine/core";
import type { ReactNode } from "react";
import { prepaymentRule } from "../accrual";
import { useCompaniesQuery, useRulesQuery } from "../api/api";
import type { CashAccess, Citation, CompanyId, EntityKind, IncomeRules, Jurisdiction, Money } from "../api/types";
import { useMoney } from "../money";
import { useTitle } from "../title";
import { Heading, Loading, Section, Source, Trouble } from "../ui";
import { YearLinks } from "../YearLinks";
import { RuleChanges } from "./RuleChanges";
import { SalesTaxRules } from "./SalesTaxRules";

export function RulesPage({ id, year }: { id: CompanyId; year: number }) {
  const companies = useCompaniesQuery();
  const company = companies.data?.find((detail) => detail.id === id)?.company;
  useTitle(`Rules ${year}`, company?.name);
  return (
    <>
      <Heading title={`Rules for ${year}`} />
      {companies.error && <Trouble error={companies.error} retry={companies.refetch} />}
      {companies.data && !company && <p>There is no such company.</p>}
      {company && <Rules jurisdiction={company.jurisdiction} companyId={id} year={year} />}
    </>
  );
}

function Rules({ jurisdiction, companyId, year }: { jurisdiction: Jurisdiction; companyId: CompanyId; year: number }) {
  const { data: sets, error, refetch } = useRulesQuery(jurisdiction);
  if (error) return <Trouble error={error} retry={refetch} />;
  if (!sets) return <Loading />;
  const rules = sets.find((set) => set.year === year);
  return (
    <Stack>
      <YearLinks years={sets.map((set) => set.year)} chosen={year} pageOf={(chosen) => `/companies/${companyId}/rules/${chosen}`} />
      {rules ? (
        <>
          <RuleChanges jurisdiction={jurisdiction} year={year} />
          <Income rules={rules.income} />
          <SalesTaxRules key={`${companyId} ${year}`} companyId={companyId} year={year} />
        </>
      ) : (
        <p>There are no rules for {year}.</p>
      )}
    </Stack>
  );
}

const kinds: Record<EntityKind, string> = { Corporation: "a corporation", Individual: "an individual" };

function Income({ rules: { accrual, cashMethod, prepayments, methodChange } }: { rules: IncomeRules }) {
  const { whole } = useMoney();
  return (
    <Section title="Income">
      <Table verticalSpacing="sm" horizontalSpacing={0}>
        <Table.Tbody>
          {(Object.keys(kinds) as EntityKind[]).map((kind) => (
            <Rule key={kind} name={`Cash for ${kinds[kind]}`} {...cashRule(cashMethod[kind], whole)} />
          ))}
          <Rule name="Accrual" text={`Anyone may use it. Income counts once it is ${accrual.dueCountsAsReceived ? "earned, due or paid" : "earned or paid"}.`} citation={accrual.citation} />
          <Rule name="Payment before the work is done" text={prepaymentRule(prepayments.deferral)} citation={prepayments.citation} />
          {methodChange && (
            <Rule
              name="Method change"
              text={`An increase ${spread(methodChange.increaseOverYears)}, a decrease ${spread(methodChange.decreaseOverYears)}.`}
              citation={methodChange.citation}
            />
          )}
          {methodChange?.restDueOnReturnToCash && (
            <Rule name="Back to cash" text="What is left of an earlier increase counts at once." citation={methodChange.restDueOnReturnToCash} />
          )}
        </Table.Tbody>
      </Table>
    </Section>
  );
}

const spread = (years: number) => (years === 1 ? "counts at once" : `is spread over ${years} years`);

function cashRule(access: CashAccess | undefined, whole: (money: Money) => string): { text: string; citation?: Citation } {
  switch (access?.type) {
    case "Always":
      return { text: "At any size.", citation: access.value.citation };
    case "UpTo": {
      const { limit, averageOverYears, citation } = access.value;
      return { text: `Up to ${whole(limit)} in average yearly receipts over the ${averageOverYears} years before.`, citation };
    }
    case "Never":
      return { text: "Not allowed.", citation: access.value.citation };
    case undefined:
      return { text: "Not allowed." };
  }
}

function Rule({ name, text, citation }: { name: string; text: ReactNode; citation?: Citation }) {
  return (
    <Table.Tr>
      <Table.Th scope="row" w="32%" fw={450} pr="md" style={{ verticalAlign: "top" }}>{name}</Table.Th>
      <Table.Td>
        {text} {citation && <Source citation={citation} />}
      </Table.Td>
    </Table.Tr>
  );
}
