import { screen } from "@testing-library/react";
import { expect, it } from "vitest";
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
