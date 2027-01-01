import { Text } from "@mantine/core";
import { whenAccrualCounts } from "../accrual";
import type { MethodDecision } from "../api/types";
import { methodName, years } from "../format";
import { useMoney } from "../money";
import { Section, Source } from "../ui";
import classes from "./WhyThisMethod.module.css";

export function WhyThisMethod({ decision, year }: { decision: MethodDecision; year: number }) {
  return (
    <Section title={`Why ${methodName(decision.method)}`}>
      <Reason decision={decision} year={year} />
      <Text c="dimmed" mt="sm">{meaning(decision)}</Text>
    </Section>
  );
}

function Reason({ decision: { wanted, cashRule, receiptsTest: test }, year }: { decision: MethodDecision; year: number }) {
  const { whole } = useMoney();
  if (wanted === "AccrualBasis") return <Text>The company has chosen accrual.</Text>;
  if (!test) {
    return (
      <Text>
        {cashRule?.type === "Always"
          ? "The company wants cash, and may use it at any size."
          : "The company wants cash, but the rules do not allow it at any size."}{" "}
        {cashRule && <Source citation={cashRule.value.citation} />}
      </Text>
    );
  }
  if (test.overYears.length === 0) return <Text>The company wants cash, and has no earlier years to be judged by.</Text>;
  return (
    <>
      <Text>
        Average receipts for {years(test.overYears)} were <Text span fw={600}>{whole(test.average)}</Text>. That is{" "}
        {test.passed ? "within" : "above"} the {year} limit of <Text span fw={600}>{whole(test.limit)}</Text>, so the company{" "}
        {test.passed ? "may use cash." : "has to use accrual."}
      </Text>
      <Meter value={test.average} limit={test.limit} />
      <Text>
        <Source citation={test.citation} />
      </Text>
    </>
  );
}

/** The mark is the limit. There is always some room beyond it. */
function Meter({ value, limit }: { value: number; limit: number }) {
  const end = Math.max(value, limit) * 1.1;
  const share = (amount: number) => `${(amount / end) * 100}%`;
  return (
    <div className={classes.meter} aria-hidden="true">
      <div className={classes.fill} style={{ width: share(value) }} data-over={value > limit} />
      <div className={classes.limit} style={{ left: share(limit) }} />
      <span style={{ right: `calc(100% - ${share(limit)})` }}>Limit</span>
    </div>
  );
}

const meaning = ({ method }: MethodDecision) =>
  method.type === "Cash" ? "Cash counts a sale when the money arrives." : whenAccrualCounts(method.value);
