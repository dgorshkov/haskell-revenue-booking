import type { ActivityKind, Status } from "../api/types";

export const statuses: Record<Status, string> = {
  Draft: "Draft",
  Unpaid: "Unpaid",
  PartlySettled: "Partly settled",
  Overdue: "Overdue",
  Settled: "Settled",
  Void: "Void",
};

export const statusColors: Record<Status, string> = {
  Draft: "gray",
  Unpaid: "indigo",
  PartlySettled: "teal",
  Overdue: "orange",
  Settled: "green",
  Void: "gray",
};

export const activities: Record<ActivityKind, string> = {
  DraftSaved: "Draft saved",
  Issued: "Issued",
  EditSaved: "Edit saved",
  EditDiscarded: "Edit discarded",
  Reissued: "Reissued",
  PaymentReceived: "Payment received",
  CreditNoteIssued: "Credit note issued",
  Voided: "Voided",
};
