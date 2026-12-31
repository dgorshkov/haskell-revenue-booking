import { describe, expect, it } from "vitest";
import { prepaymentRule, whenAccrualCounts } from "./accrual";

describe("accrual in words", () => {
  it("names everything that can make a sale count, when nothing is deferred", () => {
    expect(whenAccrualCounts({ dueCountsAsReceived: true, deferral: "NoDeferral" })).toBe(
      "Accrual counts a sale when the work is done, the payment falls due or the money arrives, whichever is first.",
    );
    expect(whenAccrualCounts({ dueCountsAsReceived: false, deferral: "NoDeferral" })).toBe(
      "Accrual counts a sale when the work is done or the money arrives, whichever is first.",
    );
  });

  it("says how long a prepayment waits", () => {
    expect(whenAccrualCounts({ dueCountsAsReceived: true, deferral: "UntilEndOfNextYear" })).toBe(
      "Accrual counts a sale when the work is done. Money that comes in, or falls due, before that waits until the end of the next year at most.",
    );
    expect(whenAccrualCounts({ dueCountsAsReceived: false, deferral: "UntilEarned" })).toBe(
      "Accrual counts a sale when the work is done. Money that comes in before that waits until it is earned, however long that takes.",
    );
  });

  it("words the rule about prepayments", () => {
    expect(prepaymentRule("NoDeferral")).toBe("Counts when it comes in.");
    expect(prepaymentRule("UntilEndOfNextYear")).toBe("May wait until the next year, as far as it is not earned yet.");
    expect(prepaymentRule("UntilEarned")).toBe("May wait until it is earned, however many years that takes.");
  });
});
