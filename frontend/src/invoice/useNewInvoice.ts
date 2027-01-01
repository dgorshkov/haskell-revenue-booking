import { useState } from "react";
import { useCreateInvoiceMutation, useSaveDraftMutation } from "../api/api";
import type { CompanyId, Day, InvoiceId, NewInvoice, Terms, UUID } from "../api/types";
import type { QueryError } from "../ui";

/**
 * Saves one new invoice, however often it takes. When an answer is lost, nobody
 * knows whether the invoice was saved, so the next attempt is the same request again.
 */
export function useNewInvoice(company: CompanyId) {
  const [send, sending] = useCreateInvoiceMutation();
  const [change, changing] = useSaveDraftMutation();
  const [request] = useState(newName);
  const [unanswered] = useState(() => new Map<CompanyId, NewInvoice>());

  /** Gives the invoice once it is saved with these terms. */
  const create = async (on: Day, terms: Terms): Promise<InvoiceId | undefined> => {
    const wanted = { request, on, terms };
    const first = unanswered.get(company) ?? wanted;
    const changed = JSON.stringify(first) !== JSON.stringify(wanted);
    unanswered.set(company, first);
    const { data: invoice, error } = await send({ company, body: first });
    if (!invoice) {
      if (!isRefusal(error)) return undefined;
      unanswered.delete(company);
      return changed ? create(on, terms) : undefined;
    }
    if (changed) {
      const { error: refused } = await change({ id: invoice.id, body: { version: 1, on, terms } });
      if (refused) return undefined;
    }
    return invoice.id;
  };

  return { create, busy: sending.isLoading || changing.isLoading, error: sending.error ?? changing.error };
}

/** The server said no, so nothing was saved. After any other error, it may have been. */
const isRefusal = (error: QueryError | undefined) => error && "status" in error && typeof error.status === "number" && error.status < 500;

/** A random UUID. `crypto.randomUUID` is missing when the page comes without HTTPS. */
function newName(): UUID {
  const digits = Array.from(crypto.getRandomValues(new Uint8Array(16)), (byte) => byte.toString(16).padStart(2, "0")).join("");
  return digits.replace(/^(.{8})(.{4})(.{4})(.{4})/, "$1-$2-$3-$4-");
}
