import { SimpleGrid, Text } from "@mantine/core";
import { useRulesQuery } from "../api/api";
import { Section, Source, Trouble } from "../ui";

export function RuleChanges({ jurisdiction, year }: { jurisdiction: string; year: number }) {
  const rules = useRulesQuery(jurisdiction);
  const changes = rules.data?.find((set) => set.year === year)?.changes;
  return (
    <Section title={`What changed in the rules for ${year}`}>
      {rules.error && <Trouble error={rules.error} retry={rules.refetch} />}
      {changes?.length === 0 && <Text c="dimmed">Nothing that is covered here.</Text>}
      <SimpleGrid cols={{ base: 1, md: 2 }} spacing="lg">
        {changes?.map((change) => (
          <div key={change.title}>
            <Text fw={500}>{change.title}</Text>
            <Text c="dimmed" size="sm">{change.detail}</Text>
            <Source citation={change.citation} />
          </div>
        ))}
      </SimpleGrid>
    </Section>
  );
}
