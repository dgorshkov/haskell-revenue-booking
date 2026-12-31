import { expect, it, vi } from "vitest";
import { date, moneyIn, parseMoney, percent, thisYear, today } from "./format";

it.each([
  ["1234.5", 123_450],
  ["$1,234.50", 123_450],
  ["0.07", 7],
  [" 12 ", 1200],
  ["8.29", 829],
  ["CA$1,234.50", 123_450],
  ["1,234,567", 123_456_700],
])("reads %s as money", (text, money) => {
  expect(parseMoney(text)).toBe(money);
});

it.each(["", "abc", "1.234", "-5", "1e3", "$", ".", "1000,50", "1,5", "1,2345", "12,34,567", "1000,", ",100"])("does not read %j as money", (text) => {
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

it("shows the cents of amounts below one dollar", () => {
  const { whole } = moneyIn("USD");
  expect([40, -40, 99, 0, 100, 149].map(whole)).toEqual(["$0.40", "-$0.40", "$0.99", "$0", "$1", "$1"]);
});

it("leaves the currency out while it is not known", () => {
  expect(moneyIn(undefined).exact(123_450)).toBe("1,234.50");
});

it("shows a date that the browser cannot write as it is", () => {
  expect(date("2025-02-23")).toBe("Feb 23, 2025");
  expect(date("2739932-01-05")).toBe("2739932-01-05");
});

it.each([
  ["America/Vancouver", "2027-01-01T02:30:00Z", "2026-12-31", 2026],
  ["Pacific/Auckland", "2026-12-31T11:30:00Z", "2027-01-01", 2027],
])("takes today from the clock of a person in %s", (zone, now, day, year) => {
  vi.stubEnv("TZ", zone);
  vi.setSystemTime(new Date(now));
  expect(today()).toBe(day);
  expect(thisYear()).toBe(year);
});
