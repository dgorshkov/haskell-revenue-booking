create table companies (
  id         integer generated always as identity primary key,
  details    jsonb not null,
  created_at timestamptz not null default now()
);

create table invoices (
  id         integer generated always as identity primary key,
  company_id integer not null references companies
);

create index on invoices (company_id);

-- Everything that ever happened to an invoice. The current state is worked out
-- from these rows and is not stored anywhere.
create table events (
  invoice_id  integer not null references invoices,
  sequence    integer not null check (sequence >= 1),
  applies_on  date not null,
  recorded_at timestamptz not null,
  event       jsonb not null,
  primary key (invoice_id, sequence)
);

create function refuse_change() returns trigger language plpgsql as $$
begin
  raise exception 'events can only be added';
end
$$;

create trigger events_only_added
  before update or delete or truncate on events
  for each statement execute function refuse_change();
