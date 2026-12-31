import type { SerializedError } from "@reduxjs/toolkit";
import type { FetchBaseQueryError } from "@reduxjs/toolkit/query";
import { useId, type ReactNode } from "react";
import type { Citation, Problem } from "./api/types";
import { moneyPattern, today } from "./format";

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

/** A form with its buttons, and the reason when the server refuses it. */
export function Form({ title, submit, busy, error, onSubmit, onCancel, extra, children }: FormProps) {
  return (
    <form
      aria-label={title}
      onSubmit={(event) => {
        event.preventDefault();
        void onSubmit();
      }}
    >
      {children}
      {error && (
        <p className="refused" role="alert">
          {messageOf(error)}
        </p>
      )}
      <p className="buttons">
        <button type="submit" className="main" disabled={busy}>
          {submit}
        </button>
        {onCancel && (
          <button type="button" onClick={onCancel}>
            Cancel
          </button>
        )}
        {extra}
      </p>
    </form>
  );
}

interface FormProps {
  title: string;
  submit: string;
  busy: boolean;
  error: QueryError | undefined;
  onSubmit: () => unknown;
  onCancel?: () => void;
  /** Another button. */
  extra?: ReactNode;
  children: ReactNode;
}

export function Field({ label, children }: { label: string; children: ReactNode }) {
  return (
    <label className="field">
      {label}
      {children}
    </label>
  );
}

interface InputProps {
  label: string;
  value: string;
  change: (value: string) => void;
}

export function MoneyField({ label, value, change }: InputProps) {
  return (
    <Field label={label}>
      <input
        inputMode="decimal"
        required
        pattern={moneyPattern}
        title="An amount like 1,234.50"
        value={value}
        onChange={(event) => { change(event.target.value); }}
      />
    </Field>
  );
}

/** The browser allows six digits for a year, unless the last day has four. */
const lastDay = "9999-12-31";

/** A day up to today, unless a later one makes sense. */
export function DayField({ label, value, change, later = false }: InputProps & { later?: boolean }) {
  return (
    <Field label={label}>
      <input type="date" required max={later ? lastDay : today()} value={value} onChange={(event) => { change(event.target.value); }} />
    </Field>
  );
}

export function TextField({ label, value, change }: InputProps) {
  return (
    <Field label={label}>
      <input required maxLength={500} value={value} onChange={(event) => { change(event.target.value); }} />
    </Field>
  );
}

export type QueryError = FetchBaseQueryError | SerializedError;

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
