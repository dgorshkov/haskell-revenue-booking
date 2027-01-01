import { cleanup, screen } from "@testing-library/react";
import type { UserEvent } from "@testing-library/user-event";
import { describe, expect, it, vi } from "vitest";
import type { CreateInvoiceRequest } from "../api/types";
import { draft } from "../test/examples";
import { lost, refusal } from "../test/fakeApi";
import { open } from "../test/open";

const create = "POST /companies/3/invoices";
const fillIn = async (user: UserEvent) => {
  await user.type(await screen.findByLabelText("Customer"), "Fable Toys");
  await user.type(screen.getByLabelText("Description"), "Website");
  await user.type(screen.getByLabelText("Price without tax"), "100");
};
const save = (user: UserEvent) => user.click(screen.getByRole("button", { name: "Save draft" }));
const changePrice = async (user: UserEvent, price: string) => {
  await user.clear(screen.getByLabelText("Price without tax"));
  await user.type(screen.getByLabelText("Price without tax"), price);
};
const named = (sent: { body: unknown }[]) => sent.map(({ body }) => (body as CreateInvoiceRequest).requestId);

describe("a new invoice", () => {
  it("is the same request when it is sent again after a lost answer, and another one when the form is opened again", async () => {
    const { api, user } = open("/companies/3/invoices/new", { [create]: lost });
    await fillIn(user);
    await save(user);
    expect(await screen.findByRole("alert")).toHaveTextContent("The server cannot be reached.");
    api.answers[create] = draft;
    await save(user);
    expect(await screen.findByRole("heading", { name: "Draft invoice" })).toBeVisible();
    expect(api.sent).toHaveLength(2);
    expect(api.sent[1]).toEqual(api.sent[0]);

    cleanup();
    const again = open("/companies/3/invoices/new", { [create]: draft });
    await fillIn(again.user);
    await save(again.user);
    expect(await screen.findByRole("heading", { name: "Draft invoice" })).toBeVisible();
    expect(named(again.api.sent)).not.toEqual(named(api.sent.slice(0, 1)));
  });

  it("gets what was changed after a lost answer as a change to the first version", async () => {
    const { api, user } = open("/companies/3/invoices/new", {
      [create]: refusal(502, "Broken", "Bad gateway"),
      "PUT /invoices/72/content": refusal(422, "Refused", "An invoice can come to at most 10,000,000,000.00 without tax."),
    });
    await fillIn(user);
    await save(user);
    await screen.findByRole("alert");
    await changePrice(user, "99999999999");
    api.answers[create] = draft;
    await save(user);
    expect(await screen.findByText(/An invoice can come to at most/)).toBeVisible();
    await changePrice(user, "250");
    api.answers["PUT /invoices/72/content"] = { ...draft, version: 2 };
    await save(user);
    expect(await screen.findByRole("heading", { name: "Draft invoice" })).toBeVisible();
    const [first] = api.sent;
    expect(api.sent).toMatchObject([
      { to: create, body: { content: { lines: [{ net: 10_000 }] } } },
      { ...first },
      { to: "PUT /invoices/72/content", body: { version: 1, content: { lines: [{ net: 9_999_999_999_900 }] } } },
      { ...first },
      { to: "PUT /invoices/72/content", body: { version: 1, on: "2026-06-15", content: { lines: [{ net: 25_000 }] } } },
    ]);
  });

  it("is sent as it is now when what was sent before turns out to be refused", async () => {
    const { api, user } = open("/companies/3/invoices/new", { [create]: lost });
    await fillIn(user);
    await changePrice(user, "0");
    await save(user);
    await screen.findByRole("alert");
    await changePrice(user, "250");
    api.answers[create] = ({ content }: CreateInvoiceRequest) =>
      content.lines[0]?.net === 0 ? refusal(422, "Refused", "Amounts have to be more than zero.") : draft;
    await save(user);
    expect(await screen.findByRole("heading", { name: "Draft invoice" })).toBeVisible();
    expect(api.sent).toMatchObject([0, 0, 25_000].map((net) => ({ to: create, body: { content: { lines: [{ net }] } } })));
    expect(new Set(named(api.sent)).size).toBe(1);
  });

  it("can be corrected after a refusal", async () => {
    const { api, user } = open("/companies/3/invoices/new", { [create]: refusal(422, "Refused", "Amounts have to be more than zero.") });
    await fillIn(user);
    await save(user);
    await screen.findByRole("alert");
    await changePrice(user, "250");
    api.answers[create] = draft;
    await save(user);
    expect(await screen.findByRole("heading", { name: "Draft invoice" })).toBeVisible();
    expect(api.sent).toMatchObject([10_000, 25_000].map((net) => ({ to: create, body: { content: { lines: [{ net }] } } })));
  });

  it("can be saved without HTTPS, where browsers make no UUIDs", async () => {
    vi.stubGlobal("crypto", { getRandomValues: crypto.getRandomValues.bind(crypto) });
    const { user } = open("/companies/3/invoices/new", { [create]: draft });
    await fillIn(user);
    await save(user);
    expect(await screen.findByRole("heading", { name: "Draft invoice" })).toBeVisible();
  });
});
