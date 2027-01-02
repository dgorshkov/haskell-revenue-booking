import { fireEvent, screen, within } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";
import { report2024, report2025 } from "../test/examples";
import { address, chooseCompany, open, section } from "../test/open";

describe("the revenue page", () => {
  it("opens the first company in the last finished year", async () => {
    open("/");
    expect(await screen.findByRole("heading", { name: "Revenue in 2025" })).toBeVisible();
    expect(address()).toBe("/companies/1/revenue/2025");
  });

  it("keeps revenue, the adjustment and sales tax apart", async () => {
    open("/companies/3/revenue/2025");
    const totals = await section("Revenue in 2025");
    expect(within(totals).getByText("$175,000")).toBeVisible();
    expect(within(totals).getByText("Recognized from invoices")).toBeVisible();
    expect(within(totals).getByText("$50,000")).toBeVisible();
    expect(within(totals).getByText("Recognized from adjustments")).toBeVisible();
    expect(within(totals).getByText("$125,000")).toBeVisible();
    expect(within(totals).getByText("$3,300")).toBeVisible();
    expect(within(totals).getByText(/not revenue/)).toBeVisible();
  });

  it("has the company as its main heading", async () => {
    open("/companies/3/revenue/2025");
    expect(await screen.findByRole("heading", { level: 1, name: "Quickstep Systems" })).toBeVisible();
  });

  it("explains why the company may not use cash any more", async () => {
    open("/companies/3/revenue/2025");
    const why = await section("Why accrual");
    expect(why).toHaveTextContent("Average receipts for 2023 to 2024 were $32,500,000. That is above the 2025 limit of $31,000,000");
    expect(within(why).getByRole("link", { name: /Rev. Proc. 2024-40/ })).toHaveAttribute("href", "https://example.test/limit");
  });

  it("explains why no company may use cash in Canada, with the source, and how long income may wait", async () => {
    open("/companies/4/revenue/2025");
    const why = await section("Why accrual");
    expect(why).toHaveTextContent("The company wants cash, but the rules do not allow it at any size.");
    expect(within(why).getByRole("link", { name: "CRA: accounting methods" })).toHaveAttribute("href", "https://example.test/cra");
    expect(why).toHaveTextContent("waits until it is earned, however long that takes");
  });

  it("explains the method change and how its adjustment is spread", async () => {
    open("/companies/3/revenue/2025");
    const change = await section("Method change");
    expect(change).toHaveTextContent("changed from cash to accrual");
    expect(change).toHaveTextContent("$500,000");
    expect(change).toHaveTextContent("Installment 1 of 4 counts this year: $125,000.");
  });

  it("says why the rest of an adjustment counts at once", async () => {
    const acceleratedBy = { label: "Rev. Proc. 2025-23", url: "https://example.test/rest" };
    open("/companies/3/revenue/2024", {
      "/companies/3/reports/2024": { ...report2024, installments: [{ changedIn: 2022, part: 3, parts: 4, amount: 25_000_000, acceleratedBy }] },
    });
    const change = await section("Method change");
    expect(change).toHaveTextContent("Back on cash, the company cannot spread the change in 2022 any longer.");
    expect(change).toHaveTextContent("All that was left of the adjustment, from installment 3 of 4 on, counts this year: $250,000.");
    expect(within(change).getByRole("link", { name: "Rev. Proc. 2025-23" })).toHaveAttribute("href", "https://example.test/rest");
  });

  it("says that a company within the limit may use cash, and shows no change", async () => {
    open("/companies/3/revenue/2024");
    expect(await section("Why cash")).toHaveTextContent("within the 2024 limit of $30,000,000");
    expect(screen.queryByRole("region", { name: "Method change" })).not.toBeInTheDocument();
  });

  it("switches company and year, and keeps both in the address", async () => {
    const { user } = open("/companies/3/revenue/2025");
    await user.click(await screen.findByRole("link", { name: "2024" }));
    expect(await screen.findByRole("heading", { name: "Revenue in 2024" })).toBeVisible();
    await chooseCompany(user, "Fernhill Design");
    expect(address()).toBe("/companies/1/revenue/2024");
  });

  it("compares cash and accrual for every year, also as a table", async () => {
    const { user } = open("/companies/3/revenue/2025");
    const comparison = await section("Cash and accrual side by side");
    expect(await within(comparison).findByRole("link", { name: "2024 Cash in force: cash $4,000, accrual $8,000" })).toBeVisible();
    await user.click(within(comparison).getByRole("radio", { name: "Table" }));
    const row = within(comparison).getByRole("row", { name: /2025/ });
    expect(within(row).getAllByRole("cell").map((cell) => cell.textContent)).toEqual(["$9,000", "$4,500", "Accrual"]);
    await user.click(within(comparison).getByRole("link", { name: "2024" }));
    expect(address()).toBe("/companies/3/revenue/2024");
  });

  it("lists what changed in the rules that year, with sources", async () => {
    open("/companies/3/revenue/2025");
    const changes = await section("What changed in the rules for 2025");
    expect(await within(changes).findByText("Maryland: cloud software 0% to 3%")).toBeVisible();
    expect(within(changes).getByRole("link", { name: /Bulletin 56/ })).toHaveAttribute("href", "https://example.test/md");
  });

  it("opens a month to its invoices, and an invoice from there", async () => {
    const { user } = open("/companies/3/revenue/2025");
    await user.click(await screen.findByRole("button", { name: /February/ }));
    const entry = screen.getByRole("row", { name: /Harbor Lights Hotel/ });
    expect(entry).toHaveTextContent("Work done");
    await user.click(within(entry).getByRole("link", { name: "2025-0004" }));
    expect(await screen.findByRole("heading", { name: "Invoice 2025-0004" })).toBeVisible();
  });

  it("shows invoices that belong partly to another year, and what they wait for", async () => {
    open("/companies/3/revenue/2025");
    const crossing = await section("Invoices that cross a year");
    expect(within(crossing).getByRole("columnheader", { name: "Net after credit notes" })).toBeVisible();
    expect(within(crossing).getByRole("row", { name: /Inkwell Printing/ })).toHaveTextContent("$2,730 when the work is done");
    expect(within(crossing).getByRole("row", { name: /Fable Toys/ })).toHaveTextContent("$500,000");
  });

  it("shows the report as it stood on an earlier date", async () => {
    const { user } = open("/companies/3/revenue/2025", {
      "/companies/3/reports/2025?asOf=2025-06-30T23%3A59%3A59.999Z": {
        ...report2025,
        totals: { ...report2025.totals, revenue: 990_000 },
      },
    });
    await user.type(await screen.findByLabelText("As it stood on"), "2025-06-30");
    expect(await screen.findByText("$9,900")).toBeVisible();
    expect(address()).toBe("/companies/3/revenue/2025?asOf=2025-06-30");
    await user.click(screen.getByRole("button", { name: "Back to today" }));
    expect(await screen.findByText("$175,000")).toBeVisible();
    expect(screen.getByLabelText("As it stood on")).toHaveValue("");
  });

  it("asks for an earlier date only where it changes something", async () => {
    const { user } = open("/companies/3/revenue/2025");
    expect(await screen.findByLabelText("As it stood on")).toBeVisible();
    await user.click(await screen.findByRole("link", { name: "Invoices" }));
    await screen.findByRole("table");
    expect(screen.queryByLabelText("As it stood on")).not.toBeInTheDocument();
  });

  it("waits for a whole year while a date is typed", async () => {
    open("/companies/3/revenue/2025", { "/companies/3/reports/2025?asOf=2025-06-30T23%3A59%3A59.999Z": report2025 });
    const field = await screen.findByLabelText("As it stood on");
    // What the browser reports after each digit of the year.
    for (const value of ["0002-06-30", "0020-06-30", "0202-06-30"]) {
      fireEvent.change(field, { target: { value } });
      expect(field).toHaveValue(value);
      expect(address()).toBe("/companies/3/revenue/2025");
    }
    fireEvent.change(field, { target: { value: "2025-06-30" } });
    expect(address()).toBe("/companies/3/revenue/2025?asOf=2025-06-30");
    fireEvent.change(field, { target: { value: "" } });
    expect(address()).toBe("/companies/3/revenue/2025");
  });

  it("keeps the earlier date when the year or the company changes", async () => {
    const at = "?asOf=2025-06-30T23%3A59%3A59.999Z";
    const { user } = open("/companies/3/revenue/2025?asOf=2025-06-30", {
      [`/companies/3/reports/2025${at}`]: report2025,
      [`/companies/3/reports/2024${at}`]: { ...report2025, year: 2024 },
      [`/companies/1/reports/2024${at}`]: { ...report2025, year: 2024 },
    });
    const comparison = await section("Cash and accrual side by side");
    expect(comparison).toHaveTextContent("This part always uses everything known today.");
    await user.click(within(comparison).getByRole("link", { name: /^2024/ }));
    expect(address()).toBe("/companies/3/revenue/2024?asOf=2025-06-30");
    await chooseCompany(user, "Fernhill Design");
    expect(address()).toBe("/companies/1/revenue/2024?asOf=2025-06-30");
  });

  it("counts what was entered until midnight on the person's own clock", async () => {
    vi.stubEnv("TZ", "America/Vancouver");
    open("/companies/3/revenue/2025?asOf=2025-06-30", {
      "/companies/3/reports/2025?asOf=2025-07-01T06%3A59%3A59.999Z": { ...report2025, totals: { ...report2025.totals, revenue: 990_000 } },
    });
    expect(await screen.findByText("$9,900")).toBeVisible();
  });

  it("has no report for a year that had not started on the chosen day, and leads to one that had", async () => {
    const { user } = open("/companies/3/revenue/2026?asOf=2024-06-30", {
      "/companies/3/reports/2024?asOf=2024-06-30T23%3A59%3A59.999Z": report2024,
    });
    expect(await screen.findByText(/2026 had not started on Jun 30, 2024/)).toBeVisible();
    expect(screen.queryByRole("region", { name: "Revenue in 2026" })).not.toBeInTheDocument();
    expect(screen.queryByRole("alert")).not.toBeInTheDocument();
    expect(screen.queryByText(/is not over yet/)).not.toBeInTheDocument();
    const lead = await screen.findByRole("link", { name: "See 2024" });
    expect(within(screen.getByRole("navigation", { name: "Year" })).getAllByRole("link").map((link) => link.textContent)).toEqual(["2023", "2024"]);
    await user.click(lead);
    expect(address()).toBe("/companies/3/revenue/2024?asOf=2024-06-30");
    expect(await screen.findByRole("region", { name: "Revenue in 2024" })).toBeVisible();
  });

  it("leads to no year when the chosen day is before the company's first", async () => {
    open("/companies/3/revenue/2025?asOf=2019-06-30");
    expect(await screen.findByText(/2025 had not started on Jun 30, 2019/)).toBeVisible();
    expect(screen.queryByRole("link", { name: /^See/ })).not.toBeInTheDocument();
  });

  it("ignores an earlier date that is not a date", async () => {
    open("/companies/3/revenue/2025?asOf=yesterday");
    expect(await screen.findByText("$175,000")).toBeVisible();
  });

  it("says when a year is not over yet", async () => {
    open("/companies/3/revenue/2026", { "/companies/3/reports/2026": { ...report2025, year: 2026 } });
    expect(await screen.findByText(/2026 is not over yet/)).toBeVisible();
  });

  it("says when a year was not over yet on the chosen day", async () => {
    open("/companies/3/revenue/2025?asOf=2025-06-30", { "/companies/3/reports/2025?asOf=2025-06-30T23%3A59%3A59.999Z": report2025 });
    expect(await screen.findByText(/2025 was not over yet/)).toBeVisible();
  });

  it("takes a year to be over at the end of its last day", async () => {
    open("/companies/3/revenue/2025?asOf=2025-12-31", { "/companies/3/reports/2025?asOf=2025-12-31T23%3A59%3A59.999Z": report2025 });
    expect(await screen.findByRole("region", { name: "Revenue in 2025" })).toBeVisible();
    expect(screen.queryByText(/not over yet/)).not.toBeInTheDocument();
  });

  it("says nothing about the figures of a year that has none", async () => {
    open("/companies/3/revenue/2028");
    expect(await screen.findByRole("alert")).toBeVisible();
    expect(screen.queryByText(/not over yet/)).not.toBeInTheDocument();
  });

  it("shows a long list of invoices that cross a year in part, until asked for all", async () => {
    const crossYearInvoices = Array.from({ length: 30 }, (_, index) => ({
      ...report2025.crossYearInvoices[1],
      invoiceId: index,
      number: `2025-${index}`,
    }));
    const { user } = open("/companies/3/revenue/2025", { "/companies/3/reports/2025": { ...report2025, crossYearInvoices } });
    const list = await section("Invoices that cross a year");
    expect(within(list).getAllByRole("row")).toHaveLength(11);
    await user.click(within(list).getByRole("button", { name: "Show all 30" }));
    expect(within(list).getAllByRole("row")).toHaveLength(31);
  });

  it("shows the backend's message when something goes wrong, and can try again", async () => {
    const { api, user } = open("/companies/3/revenue/2023");
    expect(await screen.findByRole("alert")).toHaveTextContent("Nothing at /companies/3/reports/2023");
    api.answers["/companies/3/reports/2023"] = { ...report2025, year: 2023 };
    await user.click(screen.getByRole("button", { name: "Try again" }));
    expect(await screen.findByRole("heading", { name: "Revenue in 2023" })).toBeVisible();
  });

  it("says so when an address does not exist", async () => {
    open("/nowhere");
    expect(await screen.findByText("There is nothing at this address.")).toBeVisible();
    expect(screen.getByRole("heading", { level: 1, name: "Nothing here" })).toBeVisible();
  });
});
