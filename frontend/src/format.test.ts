import { expect, it } from "vitest";
import { date, moneyIn, parseMoney, percent } from "./format";

it.each([
  ["1234.5", 123_450],
  ["$1,234.50", 123_450],
  ["0.07", 7],
  [" 12 ", 1200],
  ["8.29", 829],
  ["CA$1,234.50", 123_450],
])("reads %s as money", (text, money) => {
  expect(parseMoney(text)).toBe(money);
});

it.each(["", "abc", "1.234", "-5", "1e3", "$", "."])("does not read %j as money", (text) => {
  expect(parseMoney(text)).toBeUndefined();
});

it.each([
  [0, "0%"],
  [650, "6.5%"],
  [997.5, "9.975%"],
  [1500, "15%"],
])("shows %d basis points as a percentage", (basisPoints, text) => {
  expect(percent(basisPoints)).toBe(text);
});

it("tells Canadian dollars from those of the US", () => {
  expect(moneyIn("USD").exact(123_450)).toBe("$1,234.50");
  expect(moneyIn("CAD").exact(123_450)).toBe("CA$1,234.50");
  expect(moneyIn("CAD").whole(-123_450)).toBe("-CA$1,235");
  expect(moneyIn("CAD").short(450_000_000)).toBe("CA$4.5M");
});

it("leaves the currency out while it is not known", () => {
  expect(moneyIn(undefined).exact(123_450)).toBe("1,234.50");
});

it("shows a date that the browser cannot write as it is", () => {
  expect(date("2025-02-23")).toBe("Feb 23, 2025");
  expect(date("2739932-01-05")).toBe("2739932-01-05");
});
