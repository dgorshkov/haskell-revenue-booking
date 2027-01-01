import { useState } from "react";
import {
  useCreditMutation,
  useDiscardMutation,
  useIssueMutation,
  usePayMutation,
  useSaveDraftMutation,
  useVoidInvoiceMutation,
} from "../api/api";
import type { Action, InvoiceDetail, Jurisdiction } from "../api/types";
import { editable, parseMoney, today } from "../format";
import { DayField, Form, MoneyField, TextField } from "../ui";
import { TermsForm } from "./TermsForm";

interface ActionsProps {
  invoice: InvoiceDetail;
  jurisdiction: Jurisdiction;
  /** The buttons may be different after this, or gone. */
  onSaved: () => void;
}

/** The backend says what is possible now. Each button opens its own form. */
export function Actions({ invoice, jurisdiction, onSaved }: ActionsProps) {
  const [chosen, setChosen] = useState<{ action: Action; button: HTMLButtonElement }>();
  const cancel = () => {
    setChosen(undefined);
    chosen?.button.focus();
  };
  const saved = () => {
    setChosen(undefined);
    onSaved();
  };
  const isDraft = invoice.summary.number === null;
  const names: Record<Action, string> = {
    ChangeTerms: "Change",
    SendInvoice: isDraft ? "Issue" : "Issue again",
    DropChange: "Discard the change",
    TakePayment: "Record a payment",
    CreditCustomer: "Give a credit",
    CancelInvoice: "Void",
  };
  if (invoice.actions.length === 0) return null;
  const open = chosen && invoice.actions.includes(chosen.action) ? chosen.action : undefined;
  const props = open && { invoice, title: names[open], cancel, saved };

  return (
    <section className="section" aria-label="Actions">
      <p className="buttons">
        {invoice.actions.map((action) => (
          <button
            key={action}
            type="button"
            aria-expanded={action === open}
            onClick={(event) => { setChosen(action === open ? undefined : { action, button: event.currentTarget }); }}
          >
            {names[action]}
          </button>
        ))}
      </p>
      {props && open === "ChangeTerms" && <ChangeTerms {...props} jurisdiction={jurisdiction} />}
      {props && open === "SendInvoice" && <Send {...props} />}
      {props && open === "DropChange" && <Discard {...props} />}
      {props && open === "TakePayment" && <TakePayment {...props} />}
      {props && open === "CreditCustomer" && <GiveCredit {...props} />}
      {props && open === "CancelInvoice" && <VoidInvoice {...props} />}
    </section>
  );
}

interface Props {
  invoice: InvoiceDetail;
  title: string;
  cancel: () => void;
  saved: () => void;
}

/** Sticks to the version that the form was filled from, so that it cannot replace a newer one unseen. */
function ChangeTerms({ invoice, title, cancel, saved, jurisdiction }: Props & { jurisdiction: Jurisdiction }) {
  const [start, setStart] = useState(invoice);
  const { id, version, terms, draft, summary } = start;
  const [save, { isLoading, error, reset }] = useSaveDraftMutation();
  const startAgain = () => {
    setStart(invoice);
    reset();
  };
  return (
    <TermsForm
      key={version}
      title={title}
      submit={summary.number === null ? "Save draft" : "Save change"}
      jurisdiction={jurisdiction}
      terms={draft ?? terms}
      busy={isLoading}
      error={error}
      onCancel={cancel}
      extra={
        error && invoice.version !== version && (
          <button type="button" onClick={startAgain}>
            Start again from the latest version
          </button>
        )
      }
      onSubmit={async (on, next) => {
        if ((await save({ id, body: { version, on, terms: next } })).data) saved();
      }}
    />
  );
}

function Send({ invoice: { id, version, summary }, title, cancel, saved }: Props) {
  const [on, setOn] = useState(today());
  const [issue, { isLoading, error }] = useIssueMutation();
  const submit = async () => {
    if ((await issue({ id, body: { version, on } })).data) saved();
  };
  return (
    <Form title={title} submit="Issue invoice" busy={isLoading} error={error} onSubmit={submit} onCancel={cancel}>
      {summary.number !== null && <p className="quiet">The number and the first issue date stay the same. The tax is worked out again.</p>}
      <div className="fields">
        <DayField label="Date" value={on} change={setOn} />
      </div>
    </Form>
  );
}

function Discard({ invoice: { id, version }, title, cancel, saved }: Props) {
  const [discard, { isLoading, error }] = useDiscardMutation();
  const submit = async () => {
    if ((await discard({ id, body: { version, on: today() } })).data) saved();
  };
  return (
    <Form title={title} submit="Discard" busy={isLoading} error={error} onSubmit={submit} onCancel={cancel}>
      <p className="quiet">The customer keeps the version they have. The history shows that there was a change.</p>
    </Form>
  );
}

function TakePayment({ invoice: { id, version, summary }, title, cancel, saved }: Props) {
  const [on, setOn] = useState(today());
  const [amount, setAmount] = useState(editable(summary.outstanding));
  const [pay, { isLoading, error }] = usePayMutation();
  const submit = async () => {
    const money = parseMoney(amount);
    if (money !== undefined && (await pay({ id, body: { version, on, amount: money } })).data) saved();
  };
  return (
    <Form title={title} submit="Save payment" busy={isLoading} error={error} onSubmit={submit} onCancel={cancel}>
      <div className="fields">
        <DayField label="Date" value={on} change={setOn} />
        <MoneyField label="Amount" value={amount} change={setAmount} />
      </div>
    </Form>
  );
}

function GiveCredit({ invoice: { id, version }, title, cancel, saved }: Props) {
  const [on, setOn] = useState(today());
  const [amount, setAmount] = useState("");
  const [reason, setReason] = useState("");
  const [credit, { isLoading, error }] = useCreditMutation();
  const submit = async () => {
    const money = parseMoney(amount);
    if (money !== undefined && (await credit({ id, body: { version, on, amount: money, reason } })).data) saved();
  };
  return (
    <Form title={title} submit="Save credit" busy={isLoading} error={error} onSubmit={submit} onCancel={cancel}>
      <div className="fields">
        <DayField label="Date" value={on} change={setOn} />
        <MoneyField label="Amount with tax" value={amount} change={setAmount} />
        <TextField label="Reason" value={reason} change={setReason} />
      </div>
    </Form>
  );
}

function VoidInvoice({ invoice: { id, version }, title, cancel, saved }: Props) {
  const [on, setOn] = useState(today());
  const [reason, setReason] = useState("");
  const [voidInvoice, { isLoading, error }] = useVoidInvoiceMutation();
  const submit = async () => {
    if ((await voidInvoice({ id, body: { version, on, reason } })).data) saved();
  };
  return (
    <Form title={title} submit="Void invoice" busy={isLoading} error={error} onSubmit={submit} onCancel={cancel}>
      <p className="quiet">A void invoice keeps its number and its history, but counts nowhere. This cannot be undone.</p>
      <div className="fields">
        <DayField label="Date" value={on} change={setOn} />
        <TextField label="Reason" value={reason} change={setReason} />
      </div>
    </Form>
  );
}
