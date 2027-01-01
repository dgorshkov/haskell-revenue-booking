-- The name that the client gave to its request for a new invoice, so that the same
-- request is known when it comes again. Older and generated invoices have none.
alter table invoices add column request uuid;
create unique index on invoices (company_id, request);
