import { vi } from "vitest";
import type { Problem } from "../api/types";

/** Answers requests from a fixed set of paths, and remembers what was asked. */
export function fakeApi(answers: Record<string, unknown>) {
  const asked: string[] = [];
  vi.stubGlobal("fetch", (input: Request) => {
    const url = new URL(input.url);
    const path = url.pathname.replace(/^\/api/, "") + url.search;
    asked.push(path);
    const missing: Problem = { reason: "NotFound", message: `Nothing at ${path}` };
    const found = path in answers;
    return Promise.resolve(Response.json(found ? answers[path] : missing, { status: found ? 200 : 404 }));
  });
  return { asked, answers };
}
