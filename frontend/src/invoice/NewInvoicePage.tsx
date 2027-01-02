import { Text } from "@mantine/core";
import { useNavigate } from "react-router";
import type { CompanyId, Day, InvoiceContent } from "../api/types";
import { useTitle } from "../title";
import { Heading, Loading, Section, Trouble } from "../ui";
import { useCompany } from "../useCompany";
import { InvoiceForm } from "./InvoiceForm";
import { useNewInvoice } from "./useNewInvoice";

export function NewInvoicePage({ id }: { id: CompanyId }) {
  const { company, isLoading, error: companyError, refetch } = useCompany(id);
  const { create, busy, error } = useNewInvoice(id);
  const navigate = useNavigate();
  useTitle("New invoice", company?.name);
  const save = async (on: Day, content: InvoiceContent) => {
    const invoice = await create(on, content);
    if (invoice !== undefined) await navigate(`/invoices/${invoice}`, { replace: true });
  };
  return (
    <>
      <Heading title="New invoice" about="A draft has no number and does not count anywhere until it is issued." />
      {company ? (
        <Section title="Draft">
          <InvoiceForm title="New invoice" submit="Save draft" jurisdiction={company.jurisdiction} busy={busy} error={error} onSubmit={save} />
        </Section>
      ) : companyError ? (
        <Trouble error={companyError} retry={refetch} />
      ) : isLoading ? (
        <Loading />
      ) : (
        <Text>There is no such company.</Text>
      )}
    </>
  );
}
