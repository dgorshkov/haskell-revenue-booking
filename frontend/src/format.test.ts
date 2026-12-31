import { expect, it } from "vitest";
import { parseMoney, percent } from "./format";

it.each([
  ["1234.5", 123_450],
  ["$1,234.50", 123_450],
  ["0.07", 7],
  [" 12 ", 1200],
  ["8.29", 829],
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
