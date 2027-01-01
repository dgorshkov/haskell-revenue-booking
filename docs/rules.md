# The rules

The rules are in [`backend/rules`](../backend/rules), one JSON file per country and year from 2019 to 2027. Every rule links to its source, and each file lists what changed since the year before. You can also browse them on the app's Rules page.

This is a demo, so please don't do your taxes with it.

## Income

The app works out a company's method for each year first, and that decides when its invoices count.

```mermaid
flowchart LR
    method{"Wants cash,<br/>and may use it<br/>this year?"}
    cash["<b>Cash</b><br/>Counts when the<br/>money arrives"]
    accrual{"<b>Accrual</b><br/>Paid before the<br/>work is done?"}
    done["Counts when the<br/>work is done"]
    us["Waits for the work,<br/>to the end of<br/>next year at most"]
    canada["Waits for the work,<br/>however long<br/>it takes"]

    method -- yes --> cash
    method -- no --> accrual
    accrual -- no --> done
    accrual -- "yes, in the US" --> us
    accrual -- "yes, in Canada" --> canada
```

In the US, "paid" here includes payments that are due but haven't arrived yet.

| | United States | Canada |
|---|---|---|
| Who can use cash | Corporations whose average receipts over the previous three years are within a limit ($26M in 2019, $33M in 2027) | No corporations |
| When accrual counts income | When the work is done, the payment is due or the money arrives, whichever comes first | When the work is done, or when the money arrives if that's earlier. Being due isn't enough |
| How long unearned income can wait | Until the end of the next year | Until it's earned |
| Changing method | Increases are spread over four years, decreases count right away | Doesn't come up |

If a US company goes back to cash before the four years are up, the rest of the increase counts right away. That rule is in the files from 2021.

## Sales tax

The app covers cloud software and IT services. Rates sometimes change mid-year, so each rule also says which date picks the rate.

For the US, there's California, Maryland, Washington and Chicago. Depending on the place, the rate goes by the start of the service or the due date. Some of these are 0% in some years.

For Canada, there's HST in Ontario and Nova Scotia, and GST in Quebec, British Columbia, Manitoba and Alberta. Quebec adds QST. British Columbia and Manitoba add their own tax on cloud software. Most rates go by the invoice date. The recent changes are Nova Scotia's HST, which dropped from 15% to 14% in April 2025, and Manitoba, which started taxing cloud software in January 2026. I found no other changes, and none announced for 2027 as of December 2026.

## Shaky sources

Three of the Canadian sources aren't great. The CRA's page on accounting methods is written for self-employed people, and applying it to corporations is an interpretation. Its bulletin on prepayments dates from 1988 and is archived. The QST rate comes from a PwC summary, not from Revenu Québec.

## Adding a year or a country

For a new year, copy the previous file, say to `backend/rules/US/2028.json`, edit it, and describe what changed under `changes`. The tests list the years they expect, so update [`RulesSpec.hs`](../backend/test/RulesSpec.hs) or [`CanadaSpec.hs`](../backend/test/CanadaSpec.hs) too.

A new country is a new folder. That works as long as its rules have the same shape as these: who can use cash, what counts as received, how long prepayments can wait, how adjustments are spread, and tax rates by place and date.

The backend checks the files at startup and won't start if a file is in the wrong place, if a tax has gaps or overlaps in its dates, or if the same tax is listed twice for one place and product. If there's no file for a year, you get an error instead of a report. Quietly using the previous year's rules would give you a wrong number that looks fine.

## Out of scope

- Income tax itself.
- US companies with audited financial statements, which have a different prepayment rule.
- Tax shelters, and groups of companies that have to combine their receipts.
- Local sales tax, registration thresholds, exemptions, and transition rules for contracts signed before a rate change.
- In Canada: the other provinces and territories, customers abroad, small suppliers, and Manitoba's condition that payment was also made before 2026. Unbilled work is valued at what it will be billed at.
