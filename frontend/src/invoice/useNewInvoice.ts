import { useState } from "react";
import { useCreateInvoiceMutation, useSaveDraftMutation } from "../api/api";
import type { CompanyId, CreateInvoiceRequest, Day, InvoiceContent, InvoiceId, UUID } from "../api/types";
import type { QueryError } from "../ui";

/**
 * Saves one new invoice, however often it takes. When an answer is lost, nobody
 * knows whether the invoice was saved, so the next attempt is the same request again.
 */
export function useNewInvoice(company: CompanyId) {
  const [send, sending] = useCreateInvoiceMutation();
  const [change, changing] = useSaveDraftMutation();
  const [requestId] = useState(newRequestId);
  const [unanswered] = useState(() => new Map<CompanyId, CreateInvoiceRequest>());

  /** Gives the invoice once it is saved with this content. */
  const create = async (on: Day, content: InvoiceContent): Promise<InvoiceId | undefined> => {
    const wanted = { requestId, on, content };
    const first = unanswered.get(company) ?? wanted;
    const changed = JSON.stringify(first) !== JSON.stringify(wanted);
    unanswered.set(company, first);
    const { data: invoice, error } = await send({ company, body: first });
    if (!invoice) {
      if (!isRefusal(error)) return undefined;
      unanswered.delete(company);
      return changed ? create(on, content) : undefined;
    }
    if (changed) {
      const { error: refused } = await change({ id: invoice.id, body: { version: 1, on, content } });
      if (refused) return undefined;
    }
    return invoice.id;
  };

  return { create, busy: sending.isLoading || changing.isLoading, error: sending.error ?? changing.error };
}

/** The server said no, so nothing was saved. After any other error, it may have been. */
const isRefusal = (error: QueryError | undefined) => error && "status" in error && typeof error.status === "number" && error.status < 500;

/** A random UUID. `crypto.randomUUID` is missing when the page comes without HTTPS. */
function newRequestId(): UUID {
  const digits = Array.from(crypto.getRandomValues(new Uint8Array(16)), (byte) => byte.toString(16).padStart(2, "0")).join("");
  return digits.replace(/^(.{8})(.{4})(.{4})(.{4})/, "$1-$2-$3-$4-");
}
