import { cleanup, screen, within } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";
import { nothingYet } from "./test/fakeApi";
import { address, chooseCompany, companyButton, open } from "./test/open";

const pages = () => within(screen.getByRole("navigation", { name: "Pages" }));

describe("the sidebar", () => {
  it.each([
    ["/companies/3/revenue/2025", "Revenue"],
    ["/companies/3/invoices", "Invoices"],
    ["/companies/3/invoices/new", "Invoices"],
    ["/invoices/71", "Invoices"],
    ["/companies/3/rules/2025", "Rules"],
  ])("marks the page that is open at %s", async (path, name) => {
    open(path);
    expect(await screen.findByRole("link", { name })).toHaveAttribute("aria-current", "page");
    expect(pages().getAllByRole("link").filter((link) => link.hasAttribute("aria-current"))).toHaveLength(1);
  });

  it("says what each company is, and whose rules it follows", async () => {
    const { user } = open("/companies/3/invoices");
    await user.click(await companyButton());
    expect(await screen.findByRole("menuitem", { name: /^Fernhill Design/ })).toHaveTextContent("A small studio.");
    expect(screen.getByRole("menuitem", { name: /^Fernhill Design/ })).toHaveTextContent("United States");
    expect(screen.getByRole("menuitem", { name: /^Tamarack Software/ })).toHaveTextContent("Canada");
    expect(screen.getByRole("menuitem", { name: /^Quickstep Systems/ })).toHaveAttribute("aria-current", "true");
  });

  it.each([
    ["/companies/3/revenue/2025", "/companies/4/revenue/2025"],
    ["/companies/3/revenue/2021", "/companies/4/revenue/2023"],
    ["/companies/3/invoices?status=Settled", "/companies/4/invoices"],
    ["/companies/3/invoices/new", "/companies/4/invoices/new"],
    ["/companies/3/rules/2024", "/companies/4/rules/2024"],
    ["/invoices/71", "/companies/4/invoices"],
    ["/nowhere", "/companies/4/revenue/2025"],
  ])("leads from %s to the same page for another company", async (path, next) => {
    const { user } = open(path);
    await user.click(await screen.findByRole("button", { name: /^(Company: |Choose a company)/ }));
    await user.click(await screen.findByRole("menuitem", { name: /^Tamarack Software/ }));
    expect(address()).toBe(next);
  });

  it("stays while an invoice loads", async () => {
    const { user } = open("/companies/3/invoices", { "/invoices/71": nothingYet });
    await user.click(await screen.findByRole("link", { name: "2025-0009" }));
    expect(address()).toBe("/invoices/71");
    expect(await companyButton()).toHaveTextContent("Quickstep Systems");
    expect(pages().getAllByRole("link")).toHaveLength(3);
  });

  it("follows an invoice to its company", async () => {
    open("/invoices/80");
    expect(await companyButton()).toHaveTextContent("Tamarack Software");
  });

  it("opens with a button on a phone, and closes once a page is chosen", async () => {
    const { user } = open("/companies/3/revenue/2025");
    // The window of these tests is as wide as a laptop, where the button is hidden.
    const button = await screen.findByLabelText("Menu");
    expect(button).toHaveAttribute("aria-expanded", "false");
    await user.click(button);
    expect(button).toHaveAttribute("aria-expanded", "true");
    await user.click(screen.getByRole("link", { name: "Rules" }));
    expect(button).toHaveAttribute("aria-expanded", "false");
    await user.click(button);
    await chooseCompany(user, "Fernhill Design");
    expect(button).toHaveAttribute("aria-expanded", "false");
  });

  it("switches between light and dark, and remembers it", async () => {
    const scheme = () => document.documentElement.getAttribute("data-mantine-color-scheme");
    const { user } = open("/companies/3/invoices");
    expect(screen.getByRole("radio", { name: "System" })).toBeChecked();
    await user.click(screen.getByRole("radio", { name: "Dark" }));
    expect(scheme()).toBe("dark");
    cleanup();
    open("/companies/3/invoices");
    expect(screen.getByRole("radio", { name: "Dark" })).toBeChecked();
    expect(scheme()).toBe("dark");
  });
});

describe("the place on the page", () => {
  it("is the top after going to another page, and stays when only the year changes", async () => {
    const scrollTo = vi.spyOn(window, "scrollTo").mockClear();
    const { user } = open("/companies/3/revenue/2025");
    const years = await screen.findByRole("navigation", { name: "Year" });
    await user.click(within(years).getByRole("link", { name: "2024" }));
    await expect.poll(address).toContain("/revenue/2024");
    expect(scrollTo).not.toHaveBeenCalled();
    await user.click(pages().getByRole("link", { name: "Rules" }));
    await screen.findByRole("heading", { level: 1, name: /^Rules/ });
    expect(scrollTo).toHaveBeenCalledWith(0, 0);
  });
});

describe("the bar above the page", () => {
  it("searches without the spaces around the words", async () => {
    const { user } = open("/companies/3/revenue/2025");
    await user.type(await screen.findByRole("searchbox", { name: "Search invoices" }), "  fable {Enter}");
    await expect.poll(address).toBe("/companies/3/invoices?text=fable");
  });

  it("searches the invoices of the company", async () => {
    const { user } = open("/companies/3/revenue/2025");
    await user.type(await screen.findByRole("searchbox", { name: "Search invoices" }), "fable & co{Enter}");
    expect(address()).toBe("/companies/3/invoices?text=fable+%26+co");
    expect(await screen.findByLabelText("Customer or number")).toHaveValue("fable & co");
    expect(screen.getByRole("searchbox", { name: "Search invoices" })).toHaveValue("");
  });

  it("leads to a new invoice from every page", async () => {
    const { user } = open("/invoices/71");
    await user.click(await screen.findByRole("link", { name: "New invoice" }));
    expect(address()).toBe("/companies/3/invoices/new");
  });
});
