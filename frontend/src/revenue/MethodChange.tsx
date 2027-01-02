import { Text } from "@mantine/core";
import type { Installment, Money, Report } from "../api/types";
import { methodName } from "../format";
import { useMoney } from "../money";
import { Section, Source } from "../ui";

/** The change made this year, and what is still being spread from earlier ones. */
export function MethodChange({ report }: { report: Report }) {
  const { whole } = useMoney();
  if (!report.methodChange && report.installments.length === 0) return null;
  return (
    <Section title="Method change">
      {report.methodChange && (
        <Text>
          In {report.year} the company changed from {methodName(report.methodChange.previousMethod)} to {methodName(report.decision.method)}.{" "}
          {effect(report.methodChange.adjustment, whole)} <Source citation={report.methodChange.citation} />
        </Text>
      )}
      {report.installments.map((installment) => (
        <Text key={installment.changedIn} mt="xs">
          {share(installment, whole)} {installment.acceleratedBy && <Source citation={installment.acceleratedBy} />}
        </Text>
      ))}
    </Section>
  );
}

type Write = (money: Money) => string;

function effect(adjustment: number, whole: Write) {
  if (adjustment > 0) return `Without an adjustment, ${whole(adjustment)} of revenue would never be counted.`;
  if (adjustment < 0) return `Without an adjustment, ${whole(-adjustment)} of revenue would be counted twice.`;
  return "No revenue is missed or counted twice, so there is nothing to adjust.";
}

function share({ changedIn, part, parts, amount, acceleratedBy }: Installment, whole: Write) {
  if (acceleratedBy)
    return `Back on cash, the company cannot spread the change in ${changedIn} any longer. All that was left of the adjustment, from installment ${part} of ${parts} on, counts this year: ${whole(amount)}.`;
  const which = parts === 1 ? "All of it counts" : `Installment ${part} of ${parts} counts`;
  return `${which} this year: ${whole(amount)}${part > 1 ? `, from the change in ${changedIn}` : ""}.`;
}
