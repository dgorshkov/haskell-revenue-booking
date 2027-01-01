import type { Status, What } from "../api/types";

export const statuses: Record<Status, string> = {
  NotSent: "Draft",
  Unpaid: "Unpaid",
  PartlyPaid: "Partly paid",
  Overdue: "Overdue",
  Settled: "Settled",
  Cancelled: "Void",
};

export const statusColors: Record<Status, string> = {
  NotSent: "gray",
  Unpaid: "indigo",
  PartlyPaid: "teal",
  Overdue: "orange",
  Settled: "green",
  Cancelled: "gray",
};

export const activities: Record<What, string> = {
  DraftSaved: "Draft saved",
  Sent: "Issued",
  ChangeSaved: "Change saved",
  ChangeDiscarded: "Change discarded",
  SentAgain: "Issued again",
  Paid: "Payment",
  Credited: "Credit",
  Voided: "Voided",
};
