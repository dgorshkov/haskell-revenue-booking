import { useRulesQuery } from "../api/api";
import { Section, Source, Trouble } from "../ui";

export function RuleChanges({ jurisdiction, year }: { jurisdiction: string; year: number }) {
  const rules = useRulesQuery(jurisdiction);
  const changes = rules.data?.find((set) => set.year === year)?.changes;
  return (
    <Section title={`What changed in the rules for ${year}`}>
      {rules.error && <Trouble error={rules.error} retry={rules.refetch} />}
      {changes?.length === 0 && <p className="quiet">Nothing that is covered here.</p>}
      <ul className="changes">
        {changes?.map((change) => (
          <li key={change.title}>
            <strong>{change.title}</strong>
            <span>{change.detail}</span>
            <Source citation={change.citation} />
          </li>
        ))}
      </ul>
    </Section>
  );
}
