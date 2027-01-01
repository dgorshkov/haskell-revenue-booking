# The rules

There is one file per country and year, from 2019 to 2027, in [`backend/rules`](../backend/rules). Each rule names its source, and each file says what changed from the year before. The app shows all of it on its Rules page.

> This is a demonstration, not tax advice.

## Income

Each year, the app first decides which method the company uses. The method then decides when each invoice counts.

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

In the US, a payment that has fallen due counts as paid here, even if the money has not arrived.

| | United States | Canada |
|---|---|---|
| **Who may use cash** | A corporation whose average receipts over the three years before stay within a limit: $26M in 2019, $33M in 2027 | No corporation, whatever its size |
| **Accrual counts income when** | the work is done, the payment falls due or the money arrives, whichever is first | the work is done, or the money arrives before that. Money that is only due does not count |
| **Income that is not earned yet may wait** | until the end of the next year | until it is earned, however many years that takes |
| **Change of method** | An increase is spread over four years, a decrease counts at once | Does not come up |

In the US, a company that goes back to cash before the four years are over counts the rest of the increase at once. The files say so from 2021 on.

## Sales tax

The rate can change in the middle of a year, and a date decides which one applies. All of it is for two kinds of sale: cloud software and IT services.

| | Places | The date that decides |
|---|---|---|
| **United States** | California, Maryland, Washington and Chicago. In some places and years the rate is 0% | The start of the service or the due date, depending on the place |
| **Canada** | HST in Ontario and Nova Scotia. GST in Quebec, British Columbia, Manitoba and Alberta. Quebec adds its QST, and British Columbia and Manitoba tax cloud software on top | The date of the invoice, for most rates |

Recent changes in Canada: Nova Scotia's HST went from 15% to 14% in April 2025, and Manitoba started to tax cloud software in January 2026. No other change to these rules turned up, and none is announced for 2027 as of December 2026.

## Weaker sources

Three of the sources are weaker than the rest:

- The Canadian tax agency's page on accounting methods is written for the self-employed. Applying it to corporations is a reading of it.
- Its bulletin on prepayments is from 1988 and archived.
- The rate of the QST comes from a summary by PwC, not from Revenu Québec.

## Add a year or a country

**A new year is a new file**, like `backend/rules/US/2028.json`. Copy the year before, change what changed, and describe it under `changes`. Then add the year to [`RulesSpec.hs`](../backend/test/RulesSpec.hs), which lists the years it expects.

**A new country is a new folder**, as long as its rules fit the same shape: who may use cash, what counts as received, how long prepayments may wait, how adjustments are spread, and tax rates by place and date.

The backend checks the files when it starts, and refuses to start when

- a file is not stored under its own country and year,
- the rates of a tax leave out a day of the year, or cover one twice, or
- a tax appears twice for the same place and kind of sale.

A year without a file has no report. Falling back to another year's rules would look right and be wrong.

## Left out

- Income tax itself, and US companies with audited financial statements, which follow another rule for prepayments.
- Tax shelters, and groups of companies that have to add up their receipts.
- Local sales tax, registration thresholds, exemptions, and transition rules for contracts signed before a rate changed.
- In Canada: the other provinces and territories, customers abroad, small suppliers, and Manitoba's condition that the payment was also made before 2026. Unbilled work is valued at its price.
