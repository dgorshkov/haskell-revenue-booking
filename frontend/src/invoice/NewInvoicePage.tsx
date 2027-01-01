import { useNavigate } from "react-router";
import { useCompaniesQuery, useCreateInvoiceMutation } from "../api/api";
import type { CompanyId, Day, Terms } from "../api/types";
import { useTitle } from "../title";
import { Heading, Section } from "../ui";
import { TermsForm } from "./TermsForm";

export function NewInvoicePage({ id }: { id: CompanyId }) {
  const company = useCompaniesQuery().data?.find((entry) => entry.id === id)?.company;
  const [create, { isLoading, error }] = useCreateInvoiceMutation();
  const navigate = useNavigate();
  useTitle("New invoice", company?.name);
  const save = async (on: Day, terms: Terms) => {
    const { data } = await create({ company: id, body: { on, terms } });
    if (data) await navigate(`/invoices/${data.id}`, { replace: true });
  };
  return (
    <>
      <Heading title="New invoice" about="A draft has no number and does not count anywhere until it is issued." />
      <Section title="Draft">
        {company && (
          <TermsForm title="New invoice" submit="Save draft" jurisdiction={company.jurisdiction} busy={isLoading} error={error} onSubmit={save} />
        )}
      </Section>
    </>
  );
}
