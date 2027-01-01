import { Text } from "@mantine/core";
import { useNavigate } from "react-router";
import { useCompaniesQuery, useCreateInvoiceMutation } from "../api/api";
import type { CompanyId, Day, Terms } from "../api/types";
import { useTitle } from "../title";
import { Heading, Loading, Section, Trouble } from "../ui";
import { TermsForm } from "./TermsForm";

export function NewInvoicePage({ id }: { id: CompanyId }) {
  const companies = useCompaniesQuery();
  const company = companies.data?.find((entry) => entry.id === id)?.company;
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
      {company ? (
        <Section title="Draft">
          <TermsForm title="New invoice" submit="Save draft" jurisdiction={company.jurisdiction} busy={isLoading} error={error} onSubmit={save} />
        </Section>
      ) : companies.error ? (
        <Trouble error={companies.error} retry={companies.refetch} />
      ) : companies.isLoading ? (
        <Loading />
      ) : (
        <Text>There is no such company.</Text>
      )}
    </>
  );
}
