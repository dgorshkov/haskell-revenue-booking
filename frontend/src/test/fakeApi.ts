import { vi } from "vitest";
import type { Problem, Reason } from "../api/types";

/** An answer that says no. */
export class Refusal {
  constructor(
    readonly status: number,
    readonly problem: Problem,
  ) {}
}

export const refusal = (status: number, reason: Reason, message: string) => new Refusal(status, { reason, message });

/** An answer that does not come. */
export const nothingYet = new Promise<never>(() => undefined);

/**
 * Answers requests from a fixed set, and remembers what was sent and read. Reading is
 * named by its path alone, anything else as "POST /path".
 */
export function fakeApi(answers: Record<string, unknown>) {
  const sent: { to: string; body: unknown }[] = [];
  const read: string[] = [];
  vi.stubGlobal("fetch", async (input: Request) => {
    const url = new URL(input.url);
    const path = url.pathname.replace(/^\/api/, "") + url.search;
    const name = input.method === "GET" ? path : `${input.method} ${path}`;
    if (input.method !== "GET") sent.push({ to: name, body: await input.json() });
    else read.push(name);
    const answer = name in answers ? await answers[name] : refusal(404, "NotFound", `Nothing at ${name}`);
    return answer instanceof Refusal
      ? Response.json(answer.problem, { status: answer.status })
      : Response.json(answer);
  });
  return { sent, read, answers };
}
