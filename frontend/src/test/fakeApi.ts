import { vi } from "vitest";
import type { Problem, ProblemKind } from "../api/types";

/** An answer that says no. */
export class Refusal {
  constructor(
    readonly status: number,
    readonly problem: Problem,
  ) {}
}

export const refusal = (status: number, kind: ProblemKind, message: string) => new Refusal(status, { kind, message });

/** An answer that does not come. */
export const nothingYet = new Promise<never>(() => undefined);

/** The connection drops before the answer arrives. */
export const lost = Symbol("lost");

/**
 * Answers requests from a fixed set, and remembers what was sent and read. Reading is
 * named by its path alone, anything else as "POST /path". An answer can be a
 * function of what was sent.
 */
export function fakeApi(answers: Record<string, unknown>) {
  const sent: { to: string; body: unknown }[] = [];
  const read: string[] = [];
  vi.stubGlobal("fetch", async (input: Request) => {
    const url = new URL(input.url);
    const path = url.pathname.replace(/^\/api/, "") + url.search;
    const name = input.method === "GET" ? path : `${input.method} ${path}`;
    const body: unknown = input.method === "GET" ? undefined : await input.json();
    if (input.method === "GET") read.push(name);
    else sent.push({ to: name, body });
    const found = name in answers ? answers[name] : refusal(404, "NotFound", `Nothing at ${name}`);
    const answer: unknown = await (typeof found === "function" ? (found as (body: unknown) => unknown)(body) : found);
    if (answer === lost) throw new TypeError("Failed to fetch");
    return answer instanceof Refusal
      ? Response.json(answer.problem, { status: answer.status })
      : Response.json(answer);
  });
  return { sent, read, answers };
}
