import type { Instalment, Report } from "../api/types";
import { dollars, methodName } from "../format";
import { Section, Source } from "../ui";

/** The change made this year, and what is still being spread from earlier ones. */
export function ChangeOfMethod({ report }: { report: Report }) {
  if (!report.switch && report.instalments.length === 0) return null;
  return (
    <Section title="Change of method" className="highlight">
      {report.switch && (
        <p>
          In {report.year} the company changed from {methodName(report.switch.previously)} to {methodName(report.decision.method)}.{" "}
          {effect(report.switch.total)} <Source citation={report.switch.citation} />
        </p>
      )}
      {report.instalments.map((instalment) => (
        <p key={instalment.changedIn}>{share(instalment)}</p>
      ))}
    </Section>
  );
}

function effect(total: number) {
  if (total > 0) return `Without a correction, ${dollars(total)} of sales would never be counted.`;
  if (total < 0) return `Without a correction, ${dollars(-total)} of sales would be counted twice.`;
  return "No sale is missed or counted twice, so there is nothing to correct.";
}

function share({ changedIn, part, parts, amount }: Instalment) {
  const which = parts === 1 ? "All of it is corrected" : `Part ${part} of ${parts} is corrected`;
  return `${which} this year: ${dollars(amount)}${part > 1 ? `, from the change in ${changedIn}` : ""}.`;
}
