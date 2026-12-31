import type { Decision } from "../api/types";
import { dollars, methodName, years } from "../format";
import { Section, Source } from "../ui";

export function WhyThisMethod({ decision, year }: { decision: Decision; year: number }) {
  return (
    <Section title={`Why ${methodName(decision.method)}`}>
      <Reason decision={decision} year={year} />
      <p className="quiet">{meaning(decision)}</p>
    </Section>
  );
}

function Reason({ decision: { wanted, method, test }, year }: { decision: Decision; year: number }) {
  if (wanted === "AccrualBasis") return <p>The company has chosen accrual.</p>;
  if (!test) {
    return <p>{method.type === "Cash" ? "This kind of company may use cash at any size." : "This kind of company may not use cash."}</p>;
  }
  if (test.overYears.length === 0) return <p>The company wants cash, and has no earlier years to be judged by.</p>;
  return (
    <>
      <p>
        Average receipts for {years(test.overYears)} were <strong>{dollars(test.average)}</strong>. That is{" "}
        {test.passed ? "within" : "above"} the {year} limit of <strong>{dollars(test.limit)}</strong>, so the company{" "}
        {test.passed ? "may use cash." : "has to use accrual."}
      </p>
      <Meter value={test.average} limit={test.limit} />
      <p>
        <Source citation={test.citation} />
      </p>
    </>
  );
}

/** The mark is the limit. There is always some room beyond it. */
function Meter({ value, limit }: { value: number; limit: number }) {
  const end = Math.max(value, limit) * 1.1;
  const share = (amount: number) => `${(amount / end) * 100}%`;
  return (
    <div className="meter" aria-hidden="true">
      <div className="meter-fill" style={{ width: share(value) }} data-over={value > limit} />
      <div className="meter-limit" style={{ left: share(limit) }} />
      <span style={{ right: `calc(100% - ${share(limit)})` }}>Limit</span>
    </div>
  );
}

function meaning({ method }: Decision) {
  if (method.type === "Cash") return "Cash counts a sale when the money arrives.";
  const earliest = "Accrual counts a sale when the work is done, the payment falls due or the money arrives, whichever is first.";
  return method.value === "DeferToNextYear"
    ? "Accrual counts a sale when the work is done. Money that comes in, or falls due, before that waits until the end of the next year at most."
    : earliest;
}
