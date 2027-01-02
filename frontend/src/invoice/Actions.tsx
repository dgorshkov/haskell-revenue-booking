import { Button, Drawer, Group, Text } from "@mantine/core";
import { useDisclosure } from "@mantine/hooks";
import { IconArrowBackUp, IconBan, IconCash, IconPencil, IconReceiptRefund, IconSend } from "@tabler/icons-react";
import { useState } from "react";
import {
  useDiscardEditMutation,
  useIssueCreditNoteMutation,
  useIssueMutation,
  useRecordPaymentMutation,
  useSaveContentMutation,
  useVoidInvoiceMutation,
} from "../api/api";
import type { Action, InvoiceDetail, Jurisdiction } from "../api/types";
import { editable, parseMoney, today } from "../format";
import { DayField, Fields, Form, MoneyField, TextField } from "../ui";
import { InvoiceForm } from "./InvoiceForm";

interface ActionsProps {
  invoice: InvoiceDetail;
  jurisdiction: Jurisdiction;
  /** The buttons may be different after this, or gone. */
  onSaved: () => void;
}

const icons: Record<Action, typeof IconPencil> = {
  Edit: IconPencil,
  Issue: IconSend,
  DiscardEdit: IconArrowBackUp,
  RecordPayment: IconCash,
  IssueCreditNote: IconReceiptRefund,
  VoidInvoice: IconBan,
};

/** The backend says what is possible now. Each button opens its own form at the side. */
export function Actions({ invoice, jurisdiction, onSaved }: ActionsProps) {
  const [chosen, setChosen] = useState<{ action: Action; button: HTMLButtonElement }>();
  const [opened, { open, close }] = useDisclosure();
  const cancel = () => {
    close();
    chosen?.button.focus();
  };
  const saved = () => {
    close();
    onSaved();
  };
  const isDraft = invoice.summary.number === null;
  const names: Record<Action, string> = {
    Edit: "Edit",
    Issue: isDraft ? "Issue" : "Reissue",
    DiscardEdit: "Discard the edit",
    RecordPayment: "Record a payment",
    IssueCreditNote: "Issue a credit note",
    VoidInvoice: "Void",
  };
  const next = (["Issue", "RecordPayment"] as const).find((action) => invoice.actions.includes(action));
  const action = chosen?.action;
  const props = action && { invoice, title: names[action], cancel, saved };

  return (
    <>
      {invoice.actions.length > 0 && (
        <Group component="section" aria-label="Actions" gap="xs" mb="lg">
          {invoice.actions.map((action) => {
            const Icon = icons[action];
            return (
              <Button
                key={action}
                variant={action === next ? "filled" : "default"}
                leftSection={<Icon size={16} />}
                aria-haspopup="dialog"
                onClick={(event) => {
                  setChosen({ action, button: event.currentTarget });
                  open();
                }}
              >
                {names[action]}
              </Button>
            );
          })}
        </Group>
      )}
      {/* The keyboard goes back by hand, because after saving the button may be gone. */}
      <Drawer
        opened={opened && action !== undefined && invoice.actions.includes(action)}
        onClose={cancel}
        returnFocus={false}
        closeOnClickOutside={false}
        position="right"
        size={action === "Edit" ? "lg" : "md"}
        title={props?.title}
        closeButtonProps={{ "aria-label": "Close" }}
      >
        {props && action === "Edit" && <EditInvoice {...props} jurisdiction={jurisdiction} />}
        {props && action === "Issue" && <IssueInvoice {...props} />}
        {props && action === "DiscardEdit" && <DiscardEdit {...props} />}
        {props && action === "RecordPayment" && <RecordPayment {...props} />}
        {props && action === "IssueCreditNote" && <IssueCreditNote {...props} />}
        {props && action === "VoidInvoice" && <VoidInvoice {...props} />}
      </Drawer>
    </>
  );
}

interface Props {
  invoice: InvoiceDetail;
  title: string;
  cancel: () => void;
  saved: () => void;
}

/** Sticks to the version that the form was filled from, so that it cannot replace a newer one unseen. */
function EditInvoice({ invoice, title, cancel, saved, jurisdiction }: Props & { jurisdiction: Jurisdiction }) {
  const [start, setStart] = useState(invoice);
  const { id, version, content, pendingEdit, summary } = start;
  const [save, { isLoading, error, reset }] = useSaveContentMutation();
  const startAgain = () => {
    setStart(invoice);
    reset();
  };
  return (
    <InvoiceForm
      key={version}
      title={title}
      submit={summary.number === null ? "Save draft" : "Save edit"}
      jurisdiction={jurisdiction}
      content={pendingEdit ?? content}
      busy={isLoading}
      error={error}
      onCancel={cancel}
      extra={
        error && invoice.version !== version && (
          <Button variant="light" onClick={startAgain}>
            Start again from the latest version
          </Button>
        )
      }
      onSubmit={async (on, next) => {
        if ((await save({ id, body: { version, on, content: next } })).data) saved();
      }}
    />
  );
}

function IssueInvoice({ invoice: { id, version, summary }, title, cancel, saved }: Props) {
  const [on, setOn] = useState(today());
  const [issue, { isLoading, error }] = useIssueMutation();
  const submit = async () => {
    if ((await issue({ id, body: { version, on } })).data) saved();
  };
  return (
    <Form title={title} submit="Issue invoice" busy={isLoading} error={error} onSubmit={submit} onCancel={cancel}>
      {summary.number !== null && <Text c="dimmed">The number and the first issue date stay the same. The tax is worked out again.</Text>}
      <Fields>
        <DayField first label="Date" value={on} change={setOn} />
      </Fields>
    </Form>
  );
}

function DiscardEdit({ invoice: { id, version }, title, cancel, saved }: Props) {
  const [discardEdit, { isLoading, error }] = useDiscardEditMutation();
  const submit = async () => {
    if ((await discardEdit({ id, body: { version, on: today() } })).data) saved();
  };
  return (
    <Form title={title} submit="Discard" busy={isLoading} error={error} onSubmit={submit} onCancel={cancel}>
      <Text c="dimmed">The customer keeps the version they have. The history shows that there was an edit.</Text>
    </Form>
  );
}

function RecordPayment({ invoice: { id, version, summary }, title, cancel, saved }: Props) {
  const [on, setOn] = useState(today());
  const [amount, setAmount] = useState(summary.outstanding === null ? "" : editable(summary.outstanding));
  const [recordPayment, { isLoading, error }] = useRecordPaymentMutation();
  const submit = async () => {
    const money = parseMoney(amount);
    if (money !== undefined && (await recordPayment({ id, body: { version, on, amount: money } })).data) saved();
  };
  return (
    <Form title={title} submit="Save payment" busy={isLoading} error={error} onSubmit={submit} onCancel={cancel}>
      <Fields>
        <DayField first label="Date" value={on} change={setOn} />
        <MoneyField label="Amount" value={amount} change={setAmount} />
      </Fields>
    </Form>
  );
}

function IssueCreditNote({ invoice: { id, version }, title, cancel, saved }: Props) {
  const [on, setOn] = useState(today());
  const [amount, setAmount] = useState("");
  const [reason, setReason] = useState("");
  const [issueCreditNote, { isLoading, error }] = useIssueCreditNoteMutation();
  const submit = async () => {
    const money = parseMoney(amount);
    if (money !== undefined && (await issueCreditNote({ id, body: { version, on, amount: money, reason } })).data) saved();
  };
  return (
    <Form title={title} submit="Save credit note" busy={isLoading} error={error} onSubmit={submit} onCancel={cancel}>
      <Fields>
        <DayField first label="Date" value={on} change={setOn} />
        <MoneyField label="Amount with tax" value={amount} change={setAmount} />
        <TextField label="Reason" value={reason} change={setReason} />
      </Fields>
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
      <Text c="dimmed">A void invoice keeps its number and its history, but counts nowhere. This cannot be undone.</Text>
      <Fields>
        <DayField first label="Date" value={on} change={setOn} />
        <TextField label="Reason" value={reason} change={setReason} />
      </Fields>
    </Form>
  );
}
