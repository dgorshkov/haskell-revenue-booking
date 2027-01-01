import type { Deferral, PrepaymentTreatment } from "./api/types";

/** When a sale counts under accrual, in a sentence or two. */
export function whenAccrualCounts({ dueCountsAsReceived: due, deferral }: PrepaymentTreatment): string {
  if (deferral === "NoDeferral") {
    return `Accrual counts a sale when the work is done${due ? ", the payment falls due" : ""} or the money arrives, whichever is first.`;
  }
  const wait = deferral === "UntilEarned" ? "until it is earned, however long that takes" : "until the end of the next year at most";
  return `Accrual counts a sale when the work is done. Money that comes in${due ? ", or falls due," : ""} before that waits ${wait}.`;
}

const prepaymentRules: Record<Deferral, string> = {
  NoDeferral: "Counts when it comes in.",
  UntilEndOfNextYear: "May wait until the next year, as far as it is not earned yet.",
  UntilEarned: "May wait until it is earned, however many years that takes.",
};

export const prepaymentRule = (deferral: Deferral) => prepaymentRules[deferral];
