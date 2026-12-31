import { whenAccrualCounts } from "../accrual";
import type { Decision } from "../api/types";
import { methodName, years } from "../format";
import { useMoney } from "../money";
import { Section, Source } from "../ui";

export function WhyThisMethod({ decision, year }: { decision: Decision; year: number }) {
  return (
    <Section title={`Why ${methodName(decision.method)}`}>
      <Reason decision={decision} year={year} />
      <p className="quiet">{meaning(decision)}</p>
    </Section>
  );
}

function Reason({ decision: { wanted, cashRule, test }, year }: { decision: Decision; year: number }) {
  const { whole } = useMoney();
  if (wanted === "AccrualBasis") return <p>The company has chosen accrual.</p>;
  if (!test) {
    return (
      <p>
        {cashRule?.type === "Always"
          ? "The company wants cash, and may use it at any size."
          : "The company wants cash, but the rules do not allow it at any size."}{" "}
        {cashRule && <Source citation={cashRule.value.citation} />}
      </p>
    );
  }
  if (test.overYears.length === 0) return <p>The company wants cash, and has no earlier years to be judged by.</p>;
  return (
    <>
      <p>
        Average receipts for {years(test.overYears)} were <strong>{whole(test.average)}</strong>. That is{" "}
        {test.passed ? "within" : "above"} the {year} limit of <strong>{whole(test.limit)}</strong>, so the company{" "}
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

const meaning = ({ method }: Decision) =>
  method.type === "Cash" ? "Cash counts a sale when the money arrives." : whenAccrualCounts(method.value);
