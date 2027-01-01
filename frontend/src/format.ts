import type { Day, Method, Money } from "./api/types";

/** Ways to write money, which arrives in whole cents. Without a currency only the number is shown. */
export function moneyIn(currency: string | undefined) {
  const style = currency ? ({ style: "currency", currency } as const) : {};
  const write = (options: Intl.NumberFormatOptions) => {
    const format = new Intl.NumberFormat("en-US", { ...style, ...options });
    return (money: Money) => format.format(money / 100);
  };
  const whole = write({ maximumFractionDigits: 0 });
  const exact = write({ minimumFractionDigits: 2, maximumFractionDigits: 2 });
  return {
    /** Without cents, unless there is nothing else. */
    whole: (money: Money) => (money !== 0 && Math.abs(money) < 100 ? exact(money) : whole(money)),
    exact,
    short: write({ notation: "compact", maximumFractionDigits: 1 }),
  };
}

/** 100 basis points are 1%. */
export const percent = (basisPoints: number) => `${basisPoints / 100}%`;

const dayFormat = new Intl.DateTimeFormat("en-US", { dateStyle: "medium", timeZone: "UTC" });
const monthFormat = new Intl.DateTimeFormat("en-US", { month: "long", timeZone: "UTC" });

/** A day far outside what the browser can write stays as it is. */
export const date = (day: Day) => (isDay(day) ? dayFormat.format(new Date(day)) : day);

/**
 * For the pattern of an input: 1234, 1,234.50, $20 or CA$20. A comma has to
 * separate thousands, because elsewhere people write 1000,50 for 1000.50.
 */
export const moneyPattern = String.raw`\s*([A-Z]{0,2}\$)?(\d+|\d{1,3}(,\d{3})+)(\.\d{1,2})?\s*`;
const moneyText = new RegExp(`^${moneyPattern}$`);

/** Reads money as a person types it, without going through fractions. */
export function parseMoney(text: string): Money | undefined {
  if (!moneyText.test(text)) return undefined;
  const [units = "", hundredths = ""] = text.replace(/[^\d.]/g, "").split(".");
  return Number(units) * 100 + Number(hundredths.padEnd(2, "0"));
}

/** Money as text that can be edited. */
export const editable = (money: Money) => (money / 100).toFixed(2);

const twoDigits = (part: number) => String(part).padStart(2, "0");

/** The day on the person's own clock. */
export const today = (): Day => {
  const now = new Date();
  return [now.getFullYear(), twoDigits(now.getMonth() + 1), twoDigits(now.getDate())].join("-");
};
export const thisYear = () => new Date().getFullYear();

/** The moment a day ends on the person's own clock. */
export const endOf = (day: Day) => new Date(`${day}T23:59:59.999`).toISOString();

export const monthName = (month: number) => monthFormat.format(new Date(Date.UTC(2000, month - 1)));

export const yearOf = (day: Day) => Number(day.slice(0, 4));
export const isDay = (text: string) => /^\d{4}-\d{2}-\d{2}$/.test(text) && !Number.isNaN(Date.parse(text));

export const methodName = (method: Method) => (method.type === "Cash" ? "cash" : "accrual");

export const years = (list: number[]) => {
  const first = list[0];
  const last = list.at(-1);
  if (first === undefined || last === undefined) return "";
  return first === last ? `${first}` : `${first} to ${last}`;
};

export const capitalised = (text: string) => text.charAt(0).toUpperCase() + text.slice(1);
