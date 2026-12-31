import { render, screen, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { Provider } from "react-redux";
import { MemoryRouter, useLocation } from "react-router";
import { beforeEach, describe, expect, it, vi } from "vitest";
import { App } from "./App";
import { makeStore } from "./store";
import { answers, report2025 } from "./test/examples";
import { fakeApi } from "./test/fakeApi";

function Address() {
  const { pathname, search } = useLocation();
  return <output aria-label="address">{pathname + search}</output>;
}

function open(path: string, more: Record<string, unknown> = {}) {
  const api = fakeApi({ ...answers, ...more });
  render(
    <Provider store={makeStore()}>
      <MemoryRouter initialEntries={[path]}>
        <App />
        <Address />
      </MemoryRouter>
    </Provider>,
  );
  return { api, user: userEvent.setup() };
}

const address = () => screen.getByLabelText("address").textContent;
const section = (name: string) => screen.findByRole("region", { name });

beforeEach(() => {
  vi.useFakeTimers({ toFake: ["Date"], now: new Date("2026-06-15T12:00:00Z") });
  return () => {
    vi.useRealTimers();
  };
});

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
    expect(within(totals).getByText("$50,000")).toBeVisible();
    expect(within(totals).getByText("$125,000")).toBeVisible();
    expect(within(totals).getByText("$3,300")).toBeVisible();
    expect(within(totals).getByText(/not revenue/)).toBeVisible();
  });

  it("explains why the company may not use cash any more", async () => {
    open("/companies/3/revenue/2025");
    const why = await section("Why accrual");
    expect(why).toHaveTextContent("Average receipts for 2023 to 2024 were $32,500,000. That is above the 2025 limit of $31,000,000");
    expect(within(why).getByRole("link", { name: /Rev. Proc. 2024-40/ })).toHaveAttribute("href", "https://example.test/limit");
  });

  it("explains the switch and how its adjustment is spread", async () => {
    open("/companies/3/revenue/2025");
    const change = await section("Change of method");
    expect(change).toHaveTextContent("changed from cash to accrual");
    expect(change).toHaveTextContent("$500,000");
    expect(change).toHaveTextContent("Part 1 of 4");
  });

  it("says that a company within the limit may use cash, and shows no change", async () => {
    open("/companies/3/revenue/2024");
    expect(await section("Why cash")).toHaveTextContent("within the 2024 limit of $30,000,000");
    expect(screen.queryByRole("region", { name: "Change of method" })).not.toBeInTheDocument();
  });

  it("switches company and year, and keeps both in the address", async () => {
    const { user } = open("/companies/3/revenue/2025");
    await user.click(await screen.findByRole("link", { name: "2024" }));
    expect(await screen.findByRole("heading", { name: "Revenue in 2024" })).toBeVisible();
    await user.selectOptions(screen.getByLabelText("Company"), "Fernhill Design");
    expect(address()).toBe("/companies/1/revenue/2024");
  });

  it("compares cash and accrual for every year, also as a table", async () => {
    const { user } = open("/companies/3/revenue/2025");
    const comparison = await section("Cash and accrual side by side");
    expect(await within(comparison).findByRole("link", { name: "2024: cash $4,000, accrual $8,000. In force: cash" })).toBeVisible();
    await user.click(within(comparison).getByText("Show as a table"));
    const row = within(comparison).getByRole("row", { name: /2025/ });
    expect(within(row).getAllByRole("cell").map((cell) => cell.textContent)).toEqual(["$9,000", "$4,500", "Accrual"]);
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
    const line = screen.getByRole("row", { name: /Harbor Lights Hotel/ });
    expect(line).toHaveTextContent("Work done");
    await user.click(within(line).getByRole("link", { name: "2025-0004" }));
    expect(await screen.findByRole("heading", { name: "Invoice 2025-0004" })).toBeVisible();
    expect(screen.getByText("Website design")).toBeVisible();
  });

  it("shows invoices that belong partly to another year, and what they wait for", async () => {
    open("/companies/3/revenue/2025");
    const crossing = await section("Invoices that cross a year");
    expect(within(crossing).getByRole("row", { name: /Inkwell Printing/ })).toHaveTextContent("$2,730 when the work is done");
    expect(within(crossing).getByRole("row", { name: /Fable Toys/ })).toHaveTextContent("$500,000");
  });

  it("shows the report as it stood on an earlier date", async () => {
    const { user } = open("/companies/3/revenue/2025", {
      "/companies/3/reports/2025?asOf=2025-06-30T23%3A59%3A59Z": {
        ...report2025,
        totals: { ...report2025.totals, revenue: 990_000 },
      },
    });
    await user.type(await screen.findByLabelText("As it stood on"), "2025-06-30");
    expect(await screen.findByText("$9,900")).toBeVisible();
    expect(address()).toBe("/companies/3/revenue/2025?asOf=2025-06-30");
    await user.click(screen.getByRole("button", { name: "Back to today" }));
    expect(await screen.findByText("$175,000")).toBeVisible();
  });

  it("keeps the earlier date when the year or the company changes", async () => {
    const at = "?asOf=2025-06-30T23%3A59%3A59Z";
    const { user } = open("/companies/3/revenue/2025?asOf=2025-06-30", {
      [`/companies/3/reports/2025${at}`]: report2025,
      [`/companies/3/reports/2024${at}`]: { ...report2025, year: 2024 },
      [`/companies/1/reports/2024${at}`]: { ...report2025, year: 2024 },
    });
    const comparison = await section("Cash and accrual side by side");
    expect(comparison).toHaveTextContent("This part always uses everything known today.");
    await user.click(within(comparison).getByRole("link", { name: /^2024/ }));
    expect(address()).toBe("/companies/3/revenue/2024?asOf=2025-06-30");
    await user.selectOptions(screen.getByLabelText("Company"), "Fernhill Design");
    expect(address()).toBe("/companies/1/revenue/2024?asOf=2025-06-30");
  });

  it("ignores an earlier date that is not a date", async () => {
    open("/companies/3/revenue/2025?asOf=yesterday");
    expect(await screen.findByText("$175,000")).toBeVisible();
  });

  it("says when a year is not over yet", async () => {
    open("/companies/3/revenue/2026", { "/companies/3/reports/2026": { ...report2025, year: 2026 } });
    expect(await screen.findByText(/2026 is not over yet/)).toBeVisible();
  });

  it("shows a long list of crossing invoices in part, until asked for all", async () => {
    const crossing = Array.from({ length: 30 }, (_, index) => ({
      ...report2025.crossing[1],
      invoice: index,
      number: `2025-${index}`,
    }));
    const { user } = open("/companies/3/revenue/2025", { "/companies/3/reports/2025": { ...report2025, crossing } });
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
  });
});
