import type { Day, Method, Money } from "./api/types";

const whole = new Intl.NumberFormat("en-US", { style: "currency", currency: "USD", maximumFractionDigits: 0 });
const exact = new Intl.NumberFormat("en-US", { style: "currency", currency: "USD" });
const short = new Intl.NumberFormat("en-US", {
  style: "currency",
  currency: "USD",
  notation: "compact",
  maximumFractionDigits: 1,
});

/** Money arrives in whole cents. */
export const dollars = (money: Money) => whole.format(money / 100);
export const cents = (money: Money) => exact.format(money / 100);
export const compact = (money: Money) => short.format(money / 100);

const dayFormat = new Intl.DateTimeFormat("en-US", { dateStyle: "medium", timeZone: "UTC" });
const monthFormat = new Intl.DateTimeFormat("en-US", { month: "long", timeZone: "UTC" });

export const date = (day: Day) => dayFormat.format(new Date(day));
/** Reads money as a person types it. */
export function parseMoney(text: string): Money | undefined {
  throw new Error(`not written yet: ${text}`);
}

export const monthName = (month: number) => monthFormat.format(new Date(Date.UTC(2000, month - 1)));

export const isDay = (text: string) => /^\d{4}-\d{2}-\d{2}$/.test(text) && !Number.isNaN(Date.parse(text));

export const methodName = (method: Method) => (method.type === "Cash" ? "cash" : "accrual");

export const years = (list: number[]) => {
  const first = list[0];
  const last = list.at(-1);
  if (first === undefined || last === undefined) return "";
  return first === last ? `${first}` : `${first} to ${last}`;
};

export const capitalised = (text: string) => text.charAt(0).toUpperCase() + text.slice(1);
