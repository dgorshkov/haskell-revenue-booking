import type { Instalment, Money, Report } from "../api/types";
import { methodName } from "../format";
import { useMoney } from "../money";
import { Section, Source } from "../ui";

/** The change made this year, and what is still being spread from earlier ones. */
export function ChangeOfMethod({ report }: { report: Report }) {
  const { whole } = useMoney();
  if (!report.switch && report.instalments.length === 0) return null;
  return (
    <Section title="Change of method" className="highlight">
      {report.switch && (
        <p>
          In {report.year} the company changed from {methodName(report.switch.previously)} to {methodName(report.decision.method)}.{" "}
          {effect(report.switch.total, whole)} <Source citation={report.switch.citation} />
        </p>
      )}
      {report.instalments.map((instalment) => (
        <p key={instalment.changedIn}>{share(instalment, whole)}</p>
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

function share({ changedIn, part, parts, amount }: Instalment, whole: Write) {
  const which = parts === 1 ? "All of it is corrected" : `Part ${part} of ${parts} is corrected`;
  return `${which} this year: ${whole(amount)}${part > 1 ? `, from the change in ${changedIn}` : ""}.`;
}
