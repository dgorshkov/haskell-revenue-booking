import { useState } from "react";
import { useCreateInvoiceMutation, useSaveContentMutation } from "../api/api";
import type { CompanyId, CreateInvoiceRequest, Day, InvoiceContent, InvoiceId, UUID } from "../api/types";
import type { QueryError } from "../ui";

/**
 * Saves one new invoice, however often it takes. When an answer is lost, nobody
 * knows whether the invoice was saved, so the next attempt is the same request again.
 */
export function useNewInvoice(companyId: CompanyId) {
  const [send, sending] = useCreateInvoiceMutation();
  const [change, changing] = useSaveContentMutation();
  const [requestId] = useState(newRequestId);
  const [unanswered] = useState(() => new Map<CompanyId, CreateInvoiceRequest>());

  /** Gives the invoice once it is saved with this content. */
  const create = async (on: Day, content: InvoiceContent): Promise<InvoiceId | undefined> => {
    const wanted = { requestId, on, content };
    const first = unanswered.get(companyId) ?? wanted;
    const changed = JSON.stringify(first) !== JSON.stringify(wanted);
    unanswered.set(companyId, first);
    const { data: invoice, error } = await send({ companyId, body: first });
    if (!invoice) {
      if (!isRefusal(error)) return undefined;
      unanswered.delete(companyId);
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
