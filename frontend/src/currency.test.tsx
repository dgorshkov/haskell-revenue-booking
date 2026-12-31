import { screen } from "@testing-library/react";
import { expect, it } from "vitest";
import { nothingYet } from "./test/fakeApi";
import { open } from "./test/open";

const unmarked = /(^|[^A])\$\d/;

it.each([
  ["revenue", "/companies/4/revenue/2025", "Sales by month"],
  ["invoices", "/companies/4/invoices", undefined],
  ["invoice", "/invoices/80", "What happened"],
  ["rules", "/companies/4/rules/2025", "Sales tax"],
])("shows every amount on the %s page in Canadian dollars", async (_, path, region) => {
  open(path);
  await screen.findByLabelText("Company");
  if (region) await screen.findByRole("region", { name: region });
  expect((await screen.findAllByText(/CA\$\d/)).length).toBeGreaterThan(0);
  expect(document.body.textContent).not.toMatch(unmarked);
});

it("changes the currency with the company", async () => {
  const { user } = open("/companies/3/revenue/2025");
  expect(await screen.findAllByText("$175,000")).toHaveLength(1);
  await user.selectOptions(await screen.findByLabelText("Company"), "Tamarack Software");
  expect(await screen.findAllByText("CA$175,000")).toHaveLength(1);
});

it.each([
  ["revenue", "/companies/3/revenue/2025", "/companies/4/reports/2025", ".hero"],
  ["comparison", "/companies/3/revenue/2025", "/companies/4/overview?asIfAlways=cash", ".chart"],
  ["invoices", "/companies/3/invoices", "/companies/4/invoices", "tbody"],
  ["sales tax", "/companies/3/rules/2025", "/companies/4/sales-tax/2025", ".tax-rule"],
])("does not show the %s of the last company while the next one loads", async (_, path, slow, figures) => {
  const { user } = open(path, { [slow]: nothingYet });
  await expect.poll(() => document.querySelector(figures)).not.toBeNull();
  await user.selectOptions(await screen.findByLabelText("Company"), "Tamarack Software");
  expect(document.querySelector(figures)).toBeNull();
  expect(screen.getByLabelText("Company")).toHaveFocus();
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
