import { act, cleanup, fireEvent, screen, within } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import type { InvoiceDetail } from "../api/types";
import { canadianRules2025, draft, invoice70, rules2025, unpaid } from "../test/examples";
import { refusal } from "../test/fakeApi";
import { address, chooseCompany, open, section } from "../test/open";

const listed = () =>
  within(screen.getByRole("table"))
    .getAllByRole("row")
    .slice(1)
    .map((row) => within(row).getAllByRole("cell")[0]?.textContent);

const setDate = (label: string, value: string) => {
  fireEvent.change(screen.getByLabelText(label), { target: { value } });
};

/** Rules for Canada with a single place, Ontario. */
const inOntario = {
  "/rules/CA": [
    { ...canadianRules2025, salesTax: rules2025.salesTax.slice(0, 1).map((rule) => ({ ...rule, region: "ON", regionName: "Ontario" })) },
  ],
};

describe("the list of invoices", () => {
  it("shows drafts first, then the newest", async () => {
    open("/companies/3/invoices");
    await screen.findByRole("table");
    expect(listed()).toEqual(["Draft", "2025-0009", "2025-0004", "2024-0001", "2023-0001"]);
    expect(screen.getByRole("row", { name: /2025-0009/ })).toHaveTextContent("Unpaid");
  });

  it("can be filtered, and keeps the filters in the address", async () => {
    const { user } = open("/companies/3/invoices");
    await user.selectOptions(await screen.findByLabelText("Year"), "2025");
    expect(listed()).toEqual(["2025-0009", "2025-0004"]);
    await user.selectOptions(screen.getByLabelText("Status"), "Settled");
    expect(listed()).toEqual(["2025-0004"]);
    expect(address()).toBe("/companies/3/invoices?year=2025&status=Settled");
    await user.selectOptions(screen.getByLabelText("Year"), "All years");
    await user.type(screen.getByLabelText("Customer or number"), "fable");
    expect(listed()).toEqual(["2024-0001", "2023-0001"]);
    await user.type(screen.getByLabelText("Customer or number"), "x");
    expect(screen.getByText("No invoice matches.")).toBeVisible();
  });

  it("shows the same invoices for a link that somebody kept from before a status was renamed", async () => {
    const { user } = open("/companies/3/invoices?status=NotSent");
    await screen.findByRole("table");
    expect(listed()).toEqual(["Draft"]);
    expect(screen.getByLabelText("Status")).toHaveDisplayValue("Draft");
    await user.click(screen.getByRole("button", { name: /^Drafts/ }));
    expect(listed()).toHaveLength(5);
  });

  it("calls an invoice partly settled when a credit note lowered it and nothing was paid", async () => {
    const credited = { ...unpaid, summary: { ...unpaid.summary, status: "PartlySettled" }, creditNotes: [{ on: "2026-01-02", amount: 10_000, reason: "Late" }] };
    open("/invoices/71", { "/invoices/71": credited });
    expect(await screen.findByText("Partly settled")).toBeVisible();
  });

  it("shows what is open by status, and lists it on request", async () => {
    const { user } = open("/companies/3/invoices");
    const unpaidOnes = await screen.findByRole("button", { name: /^Unpaid/ });
    expect(unpaidOnes).toHaveTextContent("$53,3001 invoice");
    expect(screen.getByRole("button", { name: /^Drafts/ })).toHaveTextContent("$50,0001 invoice, without tax");
    expect(screen.getByRole("button", { name: /^Overdue/ })).toHaveTextContent("$0None");
    await user.click(unpaidOnes);
    expect(listed()).toEqual(["2025-0009"]);
    expect(address()).toBe("/companies/3/invoices?status=Unpaid");
    expect(unpaidOnes).toHaveAttribute("aria-pressed", "true");
    await user.click(unpaidOnes);
    expect(listed()).toHaveLength(5);
    expect(address()).toBe("/companies/3/invoices");
  });

  it("is searched without the spaces around the words", async () => {
    open("/companies/3/invoices?text=+fable+");
    await screen.findByRole("table");
    expect(listed()).toContain("Draft");
  });

  it("counts what is open among the invoices that the other filters leave", async () => {
    const { user } = open("/companies/3/invoices?status=Settled&text=fable");
    expect(await screen.findByRole("button", { name: /^Unpaid/ })).toHaveTextContent("None");
    expect(screen.getByRole("button", { name: /^Drafts/ })).toHaveTextContent("1 invoice");
    await user.click(screen.getByRole("button", { name: /^Drafts/ }));
    expect(listed()).toEqual(["Draft"]);
  });

  it("offers to clear the filters when nothing matches", async () => {
    const { user } = open("/companies/3/invoices?text=nobody&year=2025");
    await user.click(await screen.findByRole("button", { name: "Clear the filters" }));
    expect(listed()).toHaveLength(5);
    expect(address()).toBe("/companies/3/invoices");
  });

  it("says when there are no invoices at all", async () => {
    open("/companies/3/invoices", { "/companies/3/invoices": [] });
    expect(await screen.findByText("There are no invoices yet.")).toBeVisible();
    expect(screen.queryByRole("button", { name: "Clear the filters" })).not.toBeInTheDocument();
  });

  it("is there again, with its filters, on the way back from an invoice", async () => {
    const { user } = open("/companies/3/invoices?year=2025&status=Settled");
    await user.click(await screen.findByRole("link", { name: "2025-0004" }));
    await user.click(await screen.findByRole("link", { name: "All invoices" }));
    expect(address()).toBe("/companies/3/invoices?year=2025&status=Settled");
  });

  it("keeps every letter of a search that is typed faster than the page can follow", async () => {
    open("/companies/3/invoices");
    const box = await screen.findByLabelText("Customer or number");
    act(() => {
      fireEvent.change(box, { target: { value: "f" } });
      expect(box).toHaveValue("f");
      fireEvent.change(box, { target: { value: "fa" } });
      expect(box).toHaveValue("fa");
    });
    expect(box).toHaveValue("fa");
    expect(address()).toBe("/companies/3/invoices?text=fa");
  });

  it("empties the search when a link leads to the whole list", async () => {
    const { user } = open("/companies/3/invoices?text=fable");
    expect(await screen.findByLabelText("Customer or number")).toHaveValue("fable");
    await user.type(screen.getByLabelText("Customer or number"), "x");
    await user.click(screen.getByRole("link", { name: "Invoices" }));
    expect(screen.getByLabelText("Customer or number")).toHaveValue("");
    expect(listed()).toHaveLength(5);
  });

  it("keeps the rows that were opened when coming back from an invoice", async () => {
    const many = Array.from({ length: 120 }, (_, index) => ({ id: 71 + index, summary: unpaid.summary }));
    const { user } = open("/companies/3/invoices", { "/companies/3/invoices": many });
    await user.click(await screen.findByRole("button", { name: "Show more" }));
    expect(listed()).toHaveLength(100);
    expect(address()).toBe("/companies/3/invoices?rows=100");
    cleanup();
    const { user: again } = open("/companies/3/invoices?rows=100", { "/companies/3/invoices": many });
    await screen.findByRole("table");
    expect(listed()).toHaveLength(100);
    await again.click(screen.getByRole("button", { name: "Show more" }));
    expect(listed()).toHaveLength(120);
    await again.selectOptions(screen.getByLabelText("Status"), "Unpaid");
    expect(address()).toBe("/companies/3/invoices?status=Unpaid");
  });

  it("is reached from the revenue page, and leads to an invoice", async () => {
    const { user } = open("/companies/3/revenue/2025");
    await user.click(await screen.findByRole("link", { name: "Invoices" }));
    await user.click(await screen.findByRole("link", { name: "2025-0004" }));
    expect(await screen.findByRole("heading", { name: "Invoice 2025-0004" })).toBeVisible();
  });

  it("can generate a year of invoices", async () => {
    const { api, user } = open("/companies/3/invoices", { "POST /companies/3/sample-years": { added: 40 } });
    await user.click(await screen.findByRole("button", { name: "Generate a year" }));
    expect(screen.getByRole("dialog", { name: "Generate a year of invoices" })).toBeVisible();
    await user.selectOptions(screen.getByLabelText("Year to fill"), "2025");
    await user.selectOptions(screen.getByLabelText("Kind of business"), "Subscriptions");
    await user.clear(screen.getByLabelText("Net total of the invoices"));
    await user.type(screen.getByLabelText("Net total of the invoices"), "500,000");
    await user.clear(screen.getByLabelText("Number of invoices"));
    await user.type(screen.getByLabelText("Number of invoices"), "40");
    await user.click(screen.getByRole("button", { name: "Generate" }));
    expect(await screen.findByText("40 invoices were added.")).toBeVisible();
    api.answers["POST /companies/3/sample-years"] = { added: 1 };
    await user.click(screen.getByRole("button", { name: "Generate" }));
    expect(await screen.findByText("1 invoice was added.")).toBeVisible();
    expect(api.sent.slice(0, 1)).toEqual([
      {
        to: "POST /companies/3/sample-years",
        body: {
          on: "2026-06-15",
          plan: { year: 2025, business: "Subscriptions", netTotal: 50_000_000, invoices: 40, seed: expect.any(Number) as number },
        },
      },
    ]);
  });
});

describe("a new invoice", () => {
  it("needs a company", async () => {
    open("/companies/99/invoices/new");
    expect(await screen.findByText("There is no such company.")).toBeVisible();
  });

  it("says when the companies cannot be read", async () => {
    open("/companies/3/invoices/new", { "/companies": refusal(500, "Broken", "Something went wrong.") });
    expect(await screen.findByRole("alert")).toHaveTextContent("Something went wrong.");
  });

  it("is saved as a draft and then shown", async () => {
    const { api, user } = open("/companies/3/invoices", { "POST /companies/3/invoices": draft });
    await user.click(await screen.findByRole("link", { name: "New invoice" }));
    await user.type(await screen.findByLabelText("Customer"), "Fable Toys");
    await user.selectOptions(screen.getByLabelText("Place"), "Washington");
    setDate("Work starts", "2026-06-01");
    setDate("Work ends", "2026-06-10");
    await user.type(screen.getByLabelText("Description"), "Website");
    await user.selectOptions(screen.getByLabelText("Kind"), "IT services");
    await user.type(screen.getByLabelText("Price without tax"), "1,250.50");
    await user.click(screen.getByRole("button", { name: "Add a line item" }));
    await user.type(screen.getAllByLabelText("Description")[1] as HTMLElement, "Hosting");
    await user.type(screen.getAllByLabelText("Price without tax")[1] as HTMLElement, "20");
    await user.click(screen.getByRole("button", { name: "Save draft" }));
    expect(await screen.findByRole("heading", { name: "Draft invoice" })).toBeVisible();
    expect(address()).toBe("/invoices/72");
    expect(api.sent).toEqual([
      {
        to: "POST /companies/3/invoices",
        body: {
          requestId: expect.stringMatching(/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/) as string,
          on: "2026-06-15",
          content: {
            customer: { name: "Fable Toys", region: "WA" },
            work: { from: "2026-06-01", to: "2026-06-10" },
            lines: [
              { description: "Website", category: "itServices", net: 125_050 },
              { description: "Hosting", category: "software", net: 2_000 },
            ],
            paymentDays: 30,
          },
        },
      },
    ]);
  });

  it("keeps the keyboard in the form when a line item is removed", async () => {
    const { user } = open("/companies/3/invoices/new");
    await user.click(await screen.findByRole("button", { name: "Add a line item" }));
    await user.click(screen.getByRole("button", { name: "Remove line item 2" }));
    expect(screen.getByRole("button", { name: "Add a line item" })).toHaveFocus();
  });

  it("saves the place on the screen after a switch to a company in another country", async () => {
    const { api, user } = open("/companies/3/invoices/new", { ...inOntario, "POST /companies/4/invoices": draft });
    await user.type(await screen.findByLabelText("Customer"), "Fable Toys");
    await user.selectOptions(screen.getByLabelText("Place"), "Washington");
    await chooseCompany(user, "Tamarack Software");
    expect(await screen.findByRole("option", { name: "Ontario" })).toBeInTheDocument();
    expect(screen.getByLabelText("Place")).toHaveDisplayValue("Ontario");
    await user.type(screen.getByLabelText("Description"), "Plan");
    await user.type(screen.getByLabelText("Price without tax"), "100");
    await user.click(screen.getByRole("button", { name: "Save draft" }));
    expect(await screen.findByRole("heading", { name: "Draft invoice" })).toBeVisible();
    expect(api.sent).toMatchObject([
      { to: "POST /companies/4/invoices", body: { content: { customer: { name: "Fable Toys", region: "ON" }, lines: [{ category: "software" }] } } },
    ]);
  });

  it("is not sent while a price cannot be read", async () => {
    const { api, user } = open("/companies/3/invoices/new");
    await user.type(await screen.findByLabelText("Customer"), "Fable Toys");
    await user.type(screen.getByLabelText("Description"), "Website");
    await user.type(screen.getByLabelText("Price without tax"), "a lot");
    await user.click(screen.getByRole("button", { name: "Save draft" }));
    expect(screen.getByLabelText("Price without tax")).toBeInvalid();
    expect(api.sent).toEqual([]);
  });
});

describe("an invoice", () => {
  it("that was saved with a place from another country is corrected by saving it again", async () => {
    const wrong = { ...draft, companyId: 4 };
    const { api, user } = open("/invoices/72", { ...inOntario, "/invoices/72": wrong, "PUT /invoices/72/content": { ...wrong, version: 2 } });
    await user.click(await screen.findByRole("button", { name: "Edit" }));
    expect(await screen.findByLabelText("Place")).toHaveDisplayValue("Ontario");
    await user.click(screen.getByRole("button", { name: "Save draft" }));
    expect(api.sent).toMatchObject([{ body: { content: { customer: { region: "ON" } } } }]);
  });

  it("shows what was sold, the tax with its source, and what happened", async () => {
    open("/invoices/70");
    const sold = await section("What was sold");
    expect(within(sold).getByRole("row", { name: /Website design/ })).toHaveTextContent("6.6%");
    expect(within(sold).getByRole("link", { name: "Rev. Proc. 2024-40" })).toBeVisible();
    const happened = await section("What happened");
    expect(within(happened).getAllByRole("listitem").map((item) => item.textContent)).toEqual([
      expect.stringContaining("Draft saved") as string,
      expect.stringContaining("Issued") as string,
      expect.stringContaining("$53,300.00") as string,
    ]);
  });

  it("shows each tax of a line item by name, with its own rate and amount", async () => {
    const [lineItem] = invoice70.content.lines;
    if (!lineItem) throw new Error("the example has a line item");
    const tax = (name: string, basisPoints: number, amount: number) => ({ name, basisPoints, amount, decidedOn: "2025-02-01", citation: { label: name, url: "https://example.test" } });
    const twoTaxes: InvoiceDetail = {
      ...invoice70,
      content: { ...invoice70.content, lines: [{ ...lineItem, net: 100_000 }] },
      taxes: [[tax("GST", 500, 5_000), tax("QST", 997.5, 9_975)]],
    };
    open("/invoices/70", { "/invoices/70": twoTaxes });
    const sold = await section("What was sold");
    expect(within(sold).getByRole("row", { name: /GST/ })).toHaveTextContent("Website design$1,000.00GST5%$50.00");
    expect(within(sold).getByRole("row", { name: /QST/ })).toHaveTextContent("QST9.975%$99.75");
    expect(within(sold).getAllByText("Website design")).toHaveLength(1);
  });

  it("shows in which years it counts under each method", async () => {
    open("/invoices/71");
    const years = await section("Where it counts");
    expect(within(years).getByRole("row", { name: /Accrual/ })).toHaveTextContent("$30,000.00 in 2025$20,000.00 in 2026");
    expect(within(years).getByRole("row", { name: /Cash/ })).toHaveTextContent("$50,000.00 when it is paid");
    expect(await within(years).findByRole("link", { name: "2025" })).toHaveAttribute("href", "/companies/3/revenue/2025");
  });

  it.each([
    ["Draft", "Nowhere. Only issued invoices count."],
    ["Void", "Nowhere. This invoice is void."],
  ] as const)("says why an invoice that is %s counts nowhere", async (status, why) => {
    open("/invoices/72", { "/invoices/72": { ...draft, summary: { ...draft.summary, status } } });
    expect(await section("Where it counts")).toHaveTextContent(why);
  });

  it("does not lead to a year that has no rules yet", async () => {
    open("/invoices/71");
    const years = await section("Where it counts");
    await within(years).findByRole("link", { name: "2025" });
    expect(within(years).queryByRole("link", { name: "2026" })).not.toBeInTheDocument();
  });

  it("offers only what is possible now", async () => {
    open("/invoices/70");
    expect(await screen.findByRole("button", { name: "Edit" })).toBeVisible();
    for (const name of ["Issue", "Record a payment", "Issue a credit note", "Void"])
      expect(screen.queryByRole("button", { name })).not.toBeInTheDocument();
  });

  it("can be issued", async () => {
    const { api, user } = open("/invoices/72");
    await user.click(await screen.findByRole("button", { name: "Issue" }));
    api.answers["POST /invoices/72/issue"] = unpaid;
    api.answers["/invoices/72"] = { ...unpaid, id: 72 };
    setDate("Date", "2026-06-12");
    await user.click(screen.getByRole("button", { name: "Issue invoice" }));
    expect(await screen.findByRole("heading", { name: "Invoice 2025-0009" })).toBeVisible();
    expect(api.sent).toEqual([{ to: "POST /invoices/72/issue", body: { version: 1, on: "2026-06-12" } }]);
  });

  it("keeps what was typed when the server cannot be reached", async () => {
    const { api, user } = open("/invoices/71", { "POST /invoices/71/credit-notes": refusal(500, "Broken", "Something went wrong.") });
    await user.click(await screen.findByRole("button", { name: "Issue a credit note" }));
    await user.type(screen.getByLabelText("Amount with tax"), "100");
    await user.type(screen.getByLabelText("Reason"), "Late delivery");
    api.answers["/invoices/71"] = refusal(500, "Broken", "Something went wrong.");
    await user.click(screen.getByRole("button", { name: "Save credit note" }));
    expect(await screen.findByRole("alert")).toHaveTextContent("Something went wrong.");
    await expect.poll(() => api.read.filter((path) => path === "/invoices/71").length).toBe(2);
    expect(screen.getByLabelText("Reason")).toHaveValue("Late delivery");
  });

  it("keeps a form open after a click beside it", async () => {
    const { user } = open("/invoices/71");
    await user.click(await screen.findByRole("button", { name: "Issue a credit note" }));
    await user.type(screen.getByLabelText("Reason"), "Late delivery");
    await user.click(document.querySelector(".mantine-Drawer-overlay") ?? document.body);
    expect(screen.getByLabelText("Reason")).toHaveValue("Late delivery");
  });

  it("can be paid, starting from what is left", async () => {
    const { api, user } = open("/invoices/71", { "POST /invoices/71/payments": invoice70 });
    await user.click(await screen.findByRole("button", { name: "Record a payment" }));
    expect(screen.getByLabelText("Amount")).toHaveValue("53300.00");
    await user.clear(screen.getByLabelText("Amount"));
    await user.type(screen.getByLabelText("Amount"), "100");
    await user.click(screen.getByRole("button", { name: "Save payment" }));
    await expect.poll(() => api.sent).toEqual([
      { to: "POST /invoices/71/payments", body: { version: 2, on: "2026-06-15", amount: 10_000 } },
    ]);
  });

  it("keeps the place of the keyboard when a form closes", async () => {
    const { user } = open("/invoices/71", { "POST /invoices/71/payments": unpaid });
    await user.click(await screen.findByRole("button", { name: "Record a payment" }));
    await user.click(screen.getByRole("button", { name: "Cancel" }));
    expect(screen.getByRole("button", { name: "Record a payment" })).toHaveFocus();
    await user.click(screen.getByRole("button", { name: "Record a payment" }));
    await user.click(screen.getByRole("button", { name: "Save payment" }));
    await expect.poll(() => screen.queryByRole("form")).toBeNull();
    // The button may be gone once the invoice is paid, but the heading stays.
    expect(screen.getByRole("heading", { name: "Invoice 2025-0009" })).toHaveFocus();
  });

  it("opens a form at the side, and closes it with Escape", async () => {
    const { user } = open("/invoices/71");
    await user.click(await screen.findByRole("button", { name: "Record a payment" }));
    const side = screen.getByRole("dialog", { name: "Record a payment" });
    expect(side).toContainElement(screen.getByLabelText("Amount"));
    await expect.poll(() => screen.getByLabelText("Date")).toHaveFocus();
    await user.keyboard("{Escape}");
    expect(screen.queryByRole("dialog")).not.toBeInTheDocument();
    expect(screen.getByRole("button", { name: "Record a payment" })).toHaveFocus();
  });

  it("leaves no gap where the buttons were once nothing can be done", async () => {
    open("/invoices/71", { "/invoices/71": { ...unpaid, actions: [] } });
    await section("Where it counts");
    expect(screen.queryByRole("region", { name: "Actions" })).not.toBeInTheDocument();
  });

  it("can be credited or voided, with a reason", async () => {
    const { api, user } = open("/invoices/71", { "POST /invoices/71/credit-notes": unpaid, "POST /invoices/71/void": unpaid });
    await user.click(await screen.findByRole("button", { name: "Issue a credit note" }));
    await user.type(screen.getByLabelText("Amount with tax"), "10");
    await user.type(screen.getByLabelText("Reason"), "Late");
    await user.click(screen.getByRole("button", { name: "Save credit note" }));
    await user.click(await screen.findByRole("button", { name: "Void" }));
    await user.type(screen.getByLabelText("Reason"), "Sent twice");
    await user.click(screen.getByRole("button", { name: "Void invoice" }));
    await expect.poll(() => api.sent).toEqual([
      { to: "POST /invoices/71/credit-notes", body: { version: 2, on: "2026-06-15", amount: 1_000, reason: "Late" } },
      { to: "POST /invoices/71/void", body: { version: 2, on: "2026-06-15", reason: "Sent twice" } },
    ]);
  });

  it("can be edited, which waits until it is reissued", async () => {
    const { api, user } = open("/invoices/71");
    await user.click(await screen.findByRole("button", { name: "Edit" }));
    const price = await screen.findByLabelText("Price without tax");
    expect(price).toHaveValue("50000.00");
    await user.clear(price);
    await user.type(price, "40000");
    const cheaper = { ...unpaid.content, lines: [{ ...unpaid.content.lines[0], net: 4_000_000 }] };
    const changed = { ...unpaid, version: 3, pendingEdit: cheaper, actions: [...unpaid.actions, "Issue"] };
    api.answers["PUT /invoices/71/content"] = changed;
    api.answers["/invoices/71"] = changed;
    await user.click(screen.getByRole("button", { name: "Save edit" }));
    expect(await screen.findByText(/The customer has not received this edit yet/)).toHaveTextContent("$40,000.00");
    expect(api.sent).toEqual([{ to: "PUT /invoices/71/content", body: { version: 2, on: "2026-06-15", content: cheaper } }]);
    expect(screen.getByRole("button", { name: "Reissue" })).toBeVisible();
  });

  it("can go back to what the customer has", async () => {
    const changed: InvoiceDetail = { ...unpaid, pendingEdit: { ...unpaid.content, paymentDays: 60 }, actions: ["Issue", "DiscardEdit"] };
    const { api, user } = open("/invoices/71", { "/invoices/71": changed, "POST /invoices/71/discard-edit": unpaid });
    await user.click(await screen.findByRole("button", { name: "Discard the edit" }));
    expect(screen.getByText(/The customer keeps the version they have/)).toBeVisible();
    api.answers["/invoices/71"] = unpaid;
    await user.click(screen.getByRole("button", { name: "Discard" }));
    await expect.poll(() => screen.queryByText(/has not received this edit/)).toBeNull();
    expect(api.sent).toEqual([{ to: "POST /invoices/71/discard-edit", body: { version: 2, on: "2026-06-15" } }]);
  });

  it("shows a refusal next to the action, and keeps what was typed", async () => {
    const { user } = open("/invoices/71", {
      "POST /invoices/71/payments": refusal(422, "Refused", "Only 53,300.00 is left to settle on this invoice."),
    });
    await user.click(await screen.findByRole("button", { name: "Record a payment" }));
    await user.clear(screen.getByLabelText("Amount"));
    await user.type(screen.getByLabelText("Amount"), "99,999");
    await user.click(screen.getByRole("button", { name: "Save payment" }));
    const form = screen.getByRole("form", { name: "Record a payment" });
    expect(await within(form).findByRole("alert")).toHaveTextContent("Only 53,300.00 is left");
    expect(screen.getByLabelText("Amount")).toHaveValue("99,999");
  });

  it("does not replace what somebody else has changed", async () => {
    const theirs = { ...unpaid, version: 3, pendingEdit: { ...unpaid.content, customer: { name: "Theirs", region: "WA" } } };
    const { api, user } = open("/invoices/71", { "PUT /invoices/71/content": refusal(409, "Conflict", "Somebody else has changed this invoice.") });
    await user.click(await screen.findByRole("button", { name: "Edit" }));
    await user.type(await screen.findByLabelText("Customer"), " mine");
    api.answers["/invoices/71"] = theirs;
    await user.click(screen.getByRole("button", { name: "Save edit" }));
    await screen.findByRole("button", { name: "Start again from the latest version" });
    await user.click(screen.getByRole("button", { name: "Save edit" }));
    await expect.poll(() => api.sent.map(({ body }) => (body as { version: number }).version)).toEqual([2, 2]);
    await user.click(await screen.findByRole("button", { name: "Start again from the latest version" }));
    expect(screen.getByLabelText("Customer")).toHaveValue("Theirs");
    expect(screen.queryByRole("alert")).not.toBeInTheDocument();
    await user.click(screen.getByRole("button", { name: "Save edit" }));
    await expect.poll(() => api.sent.at(-1)?.body).toMatchObject({ version: 3 });
  });

  it("shows no tax before it is decided", async () => {
    const { user } = open("/invoices/72");
    const sold = await section("What was sold");
    expect(within(sold).getByRole("row", { name: /Total/ })).toHaveTextContent(/^Total\$50,000\.00$/);
    expect(sold).toHaveTextContent("Without tax: $50,000.00. Tax is added when the invoice is issued.");
    expect(sold).not.toHaveTextContent("$0.00");
    await user.click(screen.getByRole("link", { name: "Invoices" }));
    expect(await screen.findByRole("row", { name: /Draft/ })).toHaveTextContent("$50,000.00 + tax–Draft");
  });

  it("reads the invoice again when somebody else has changed it", async () => {
    const { api, user } = open("/invoices/71", {
      "POST /invoices/71/void": refusal(409, "Conflict", "Somebody else has changed this invoice."),
    });
    await user.click(await screen.findByRole("button", { name: "Void" }));
    api.answers["/invoices/71"] = { ...unpaid, version: 5 };
    await user.type(screen.getByLabelText("Reason"), "Sent twice");
    await user.click(screen.getByRole("button", { name: "Void invoice" }));
    expect(await screen.findByRole("alert")).toHaveTextContent("Somebody else has changed this invoice.");
    api.answers["POST /invoices/71/void"] = unpaid;
    await user.click(screen.getByRole("button", { name: "Void invoice" }));
    await expect.poll(() => api.sent.at(-1)?.body).toMatchObject({ version: 5 });
  });
});
