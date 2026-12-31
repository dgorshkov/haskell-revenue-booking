import { useNavigate } from "react-router";
import { useCompaniesQuery, useCreateInvoiceMutation } from "../api/api";
import type { CompanyId, Day, Terms } from "../api/types";
import { Top } from "../Top";
import { Section } from "../ui";
import { TermsForm } from "./TermsForm";

export function NewInvoicePage({ id }: { id: CompanyId }) {
  const company = useCompaniesQuery().data?.find((entry) => entry.id === id)?.company;
  const [create, { isLoading, error }] = useCreateInvoiceMutation();
  const navigate = useNavigate();
  const save = async (on: Day, terms: Terms) => {
    const { data } = await create({ company: id, body: { on, terms } });
    if (data) await navigate(`/invoices/${data.id}`, { replace: true });
  };
  return (
    <>
      <Top title="New invoice" company={id} pageOf={(next) => `/companies/${next.id}/invoices/new`} />
      <main className="page">
        <h1>New invoice</h1>
        <Section title="Draft">
          <p className="quiet">A draft has no number and does not count anywhere until it is issued.</p>
          {company && (
            <TermsForm title="New invoice" submit="Save draft" jurisdiction={company.jurisdiction} busy={isLoading} error={error} onSubmit={save} />
          )}
        </Section>
      </main>
    </>
  );
}
