import { screen } from "@testing-library/react";
import { expect, it } from "vitest";
import { nothingYet } from "./test/fakeApi";
import { chooseCompany, companyButton, open } from "./test/open";

const unmarked = /(^|[^A])\$\d/;

it.each([
  ["revenue", "/companies/4/revenue/2025", "Recognized by month"],
  ["invoices", "/companies/4/invoices", undefined],
  ["invoice", "/invoices/80", "What happened"],
  ["rules", "/companies/4/rules/2025", "Sales tax"],
])("shows every amount on the %s page in Canadian dollars", async (_, path, region) => {
  open(path);
  await companyButton();
  if (region) await screen.findByRole("region", { name: region });
  expect((await screen.findAllByText(/CA\$\d/)).length).toBeGreaterThan(0);
  expect(document.body.textContent).not.toMatch(unmarked);
});

it("changes the currency with the company", async () => {
  const { user } = open("/companies/3/revenue/2025");
  expect(await screen.findAllByText("$175,000")).toHaveLength(1);
  await chooseCompany(user, "Tamarack Software");
  expect(await screen.findAllByText("CA$175,000")).toHaveLength(1);
});

it.each([
  ["revenue", "/companies/3/revenue/2025", "/companies/4/reports/2025", () => screen.queryByRole("region", { name: "Revenue in 2025" })],
  ["comparison", "/companies/3/revenue/2025", "/companies/4/overview?asIfAlways=cash", () => screen.queryByRole("region", { name: "Cash and accrual side by side" })],
  ["invoices", "/companies/3/invoices", "/companies/4/invoices", () => screen.queryByRole("table")],
  ["sales tax", "/companies/3/rules/2025", "/companies/4/sales-tax/2025", () => screen.queryByRole("button", { name: /Washington, IT services/ })],
])("does not show the %s of the last company while the next one loads", async (_, path, slow, figures) => {
  const { user } = open(path, { [slow]: nothingYet });
  await expect.poll(figures).not.toBeNull();
  await chooseCompany(user, "Tamarack Software");
  expect(figures()).toBeNull();
  await expect.poll(companyButton).toHaveFocus();
});

it.each([
  ["/companies/3/revenue/2025", "Revenue 2025 · Quickstep Systems"],
  ["/companies/3/invoices", "Invoices · Quickstep Systems"],
  ["/companies/3/invoices/new", "New invoice · Quickstep Systems"],
  ["/companies/3/rules/2025", "Rules 2025 · Quickstep Systems"],
  ["/invoices/71", "Invoice 2025-0009 · Quickstep Systems"],
  ["/invoices/72", "Draft invoice · Quickstep Systems"],
  ["/nowhere", "Nothing here · Revenue booking"],
])("names the page at %s in the title", async (path, title) => {
  open(path);
  await expect.poll(() => document.title).toBe(title);
});
