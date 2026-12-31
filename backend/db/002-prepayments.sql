-- How long prepayments may wait is up to the rules now, not to the company.
update companies
set details = jsonb_set(details, '{prepayments}', '"Defer"')
where details ->> 'prepayments' = 'DeferToNextYear';
