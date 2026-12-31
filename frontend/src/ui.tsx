import type { SerializedError } from "@reduxjs/toolkit";
import type { FetchBaseQueryError } from "@reduxjs/toolkit/query";
import { useId, type ReactNode } from "react";
import type { Citation, Problem } from "./api/types";

/** A titled part of a page. */
export function Section({ title, children, className = "" }: { title: string; children: ReactNode; className?: string }) {
  const heading = useId();
  return (
    <section aria-labelledby={heading} className={`section ${className}`}>
      <h2 id={heading}>{title}</h2>
      {children}
    </section>
  );
}

export function Source({ citation }: { citation: Citation }) {
  return (
    <a className="source" href={citation.url} target="_blank" rel="noreferrer">
      {citation.label}
    </a>
  );
}

export function Loading() {
  return (
    <p className="page quiet" role="status">
      Loading…
    </p>
  );
}

type QueryError = FetchBaseQueryError | SerializedError;

export function Trouble({ error, retry }: { error: QueryError; retry: () => unknown }) {
  return (
    <div className="trouble" role="alert">
      <p>{messageOf(error)}</p>
      <button type="button" onClick={() => void retry()}>
        Try again
      </button>
    </div>
  );
}

export function messageOf(error: QueryError): string {
  if ("data" in error && isProblem(error.data)) return error.data.message;
  return "The server cannot be reached.";
}

const isProblem = (data: unknown): data is Problem => typeof data === "object" && data !== null && "message" in data;
