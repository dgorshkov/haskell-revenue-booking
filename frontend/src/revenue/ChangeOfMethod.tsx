import { Text } from "@mantine/core";
import type { Instalment, Money, Report } from "../api/types";
import { methodName } from "../format";
import { useMoney } from "../money";
import { Section, Source } from "../ui";

/** The change made this year, and what is still being spread from earlier ones. */
export function ChangeOfMethod({ report }: { report: Report }) {
  const { whole } = useMoney();
  if (!report.switch && report.instalments.length === 0) return null;
  return (
    <Section title="Change of method">
      {report.switch && (
        <Text>
          In {report.year} the company changed from {methodName(report.switch.previously)} to {methodName(report.decision.method)}.{" "}
          {effect(report.switch.total, whole)} <Source citation={report.switch.citation} />
        </Text>
      )}
      {report.instalments.map((instalment) => (
        <Text key={instalment.changedIn} mt="xs">
          {share(instalment, whole)} {instalment.broughtForward && <Source citation={instalment.broughtForward} />}
        </Text>
      ))}
    </Section>
  );
}

type Write = (money: Money) => string;

function effect(total: number, whole: Write) {
  if (total > 0) return `Without a correction, ${whole(total)} of sales would never be counted.`;
  if (total < 0) return `Without a correction, ${whole(-total)} of sales would be counted twice.`;
  return "No sale is missed or counted twice, so there is nothing to correct.";
}

function share({ changedIn, part, parts, amount, broughtForward }: Instalment, whole: Write) {
  if (broughtForward)
    return `Back on cash, the company cannot spread the change in ${changedIn} any longer. All that was left of it, from part ${part} of ${parts} on, is corrected this year: ${whole(amount)}.`;
  const which = parts === 1 ? "All of it is corrected" : `Part ${part} of ${parts} is corrected`;
  return `${which} this year: ${whole(amount)}${part > 1 ? `, from the change in ${changedIn}` : ""}.`;
}
