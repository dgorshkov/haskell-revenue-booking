import { screen, within } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import { address, open, section } from "../test/open";

describe("the rule book", () => {
  it("is reached from every page, and moves from year to year", async () => {
    const { user } = open("/companies/3/invoices");
    await user.click(await screen.findByRole("link", { name: "Rules" }));
    expect(await screen.findByRole("heading", { name: "Rules for 2025" })).toBeVisible();
    await user.click(await screen.findByRole("link", { name: "2024" }));
    expect(await screen.findByRole("heading", { name: "Rules for 2024" })).toBeVisible();
    expect(address()).toBe("/companies/3/rules/2024");
    expect(await screen.findByText("Nothing that is covered here.")).toBeVisible();
  });

  it("shows what changed, with sources", async () => {
    open("/companies/3/rules/2025");
    const changes = await section("What changed in the rules for 2025");
    expect(await within(changes).findByRole("link", { name: "Bulletin 56" })).toBeVisible();
  });

  it("says how its sales tax differs from that on the revenue page", async () => {
    open("/companies/3/rules/2025");
    expect(await section("Sales tax")).toHaveTextContent("The revenue page counts sales tax in the year of the invoice, less credit notes.");
  });

  it("says who may use cash, and how income is counted", async () => {
    open("/companies/3/rules/2025");
    const income = await section("Income");
    const row = (name: RegExp) => within(income).getByRole("row", { name });
    expect(row(/^Cash for a corporation/)).toHaveTextContent("Up to $31,000,000 in average yearly receipts over the 3 years before");
    expect(row(/^Cash for an individual/)).toHaveTextContent("At any size");
    expect(row(/^Payment before the work is done/)).toHaveTextContent("May wait until the next year");
    expect(row(/^Method change/)).toHaveTextContent("An increase is spread over 4 years, a decrease counts at once");
    expect(row(/^Back to cash/)).toHaveTextContent("What is left of an earlier increase counts at once");
    expect(within(income).getAllByRole("link", { name: "Rev. Proc. 2024-40" })).toHaveLength(5);
  });

  it("shows the rates, what decides them, and the invoices they were used on", async () => {
    const { user } = open("/companies/3/rules/2025");
    const washington = await screen.findByRole("button", { name: /Washington, IT services/ });
    expect(washington).toHaveTextContent("Sales tax 0% until Sep 30, 2025, then 6.5%");
    expect(washington).toHaveTextContent("2 line items");
    expect(washington).toHaveTextContent("$650");
    await user.click(washington);
    expect(screen.getByText(/The day the service starts decides the rate/)).toBeVisible();
    expect(screen.getByRole("link", { name: "ESSB 5814" })).toBeVisible();
    expect(screen.getByRole("row", { name: /Harbor Lights Hotel/ })).toHaveTextContent("0%");
    const taxed = screen.getByRole("row", { name: /Inkwell Printing/ });
    expect(taxed).toHaveTextContent("6.5%$650.00");
    await user.click(within(taxed).getByRole("link", { name: "2025-0009" }));
    expect(await screen.findByRole("heading", { name: "Invoice 2025-0009" })).toBeVisible();
  });

  it("explains a rule that no invoice needed, too", async () => {
    const { user } = open("/companies/3/rules/2025");
    await user.click(await screen.findByRole("button", { name: /California, IT services/ }));
    expect(screen.getByText(/The day the payment is due decides the rate/)).toBeVisible();
    expect(screen.getByText("No invoice of this company needed this rule in 2025.")).toBeVisible();
  });

  it("says so when there are no rules for a year", async () => {
    open("/companies/3/rules/2031");
    expect(await screen.findByText("There are no rules for 2031.")).toBeVisible();
  });
});
