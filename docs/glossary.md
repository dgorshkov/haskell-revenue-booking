# Glossary

One word for each thing, the same in the code, the API, the pages and the docs.

## Invoices

| Word | Meaning |
|---|---|
| **Line item** | One row of an invoice, with a description, a category and a net amount. The only thing that can have a price. |
| **Net total, sales tax total, gross total** | The line items together, the tax on them, and both. An invoice has totals, not a price. |
| **Draft** | An invoice that has never been issued. Nothing else is a draft. |
| **Issue, reissue** | Give the customer the invoice, or a new revision of it. |
| **Pending edit** | A change to an issued invoice that is saved but not reissued. The customer still has the old one. |
| **Credit note** | Lowers what an issued invoice comes to. Its amount includes tax. |
| **Settled** | Nothing is left to pay, because of payments, credit notes or both. |
| **Void** | An issued invoice that was withdrawn. It stays on record and counts for nothing. |

## Revenue

| Word | Meaning |
|---|---|
| **Recognize** | Count an amount as revenue of a certain day. |
| **Revenue entry** | An amount that is recognized on one day, and the reason. Not a "booking", which in SaaS is the value of a signed contract. |
| **Earned** | The work behind it is done. Work over a period is earned evenly, day by day. |
| **Prepayment** | Money received before the work is done. |
| **Deferral** | Waiting to recognize a prepayment until it is earned, or for as long as the rules allow. |
| **Gross receipts test** | Decides whether a company may use the cash method in a year. |
| **First year** | The year in which a company's books start. Nothing can be dated before it. |
| **Method change** | The switch from cash to accrual or back. |
| **Adjustment** | What a method change leaves to be added or taken off, so that nothing counts twice or never. |
| **Installment** | The part of an adjustment that is recognized in one year. Installments that count earlier than planned are accelerated. In bookkeeping, "brought forward" means something else: a balance from the period before. |

## Rules

| Word | Meaning |
|---|---|
| **Rule set** | Everything that applies in one jurisdiction in one year. |
| **Rule book** | All rule sets. "Books" alone are a company's accounts. |
| **Sales tax** | Also stands for GST, HST, PST, QST and RST. Use tax is another tax, and the app does not cover it. |

Stored events keep the names they were first stored with, because they can never be rewritten. [`stored-events.json`](../backend/test/stored-events.json) has one of each.
