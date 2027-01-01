# Revenue booking

**Which year does an invoice count in?** This demo app answers that for companies in the US and Canada, and shows why.

Take a three-year plan for $36,000, sold and paid on November 1, 2024. The same invoice gives three different answers:

| Counts in | 2024 | 2025 | 2026 | 2027 |
|---|--:|--:|--:|--:|
| Cash method | $36,000.00 | | | |
| Accrual, US rules | $2,005.48 | $33,994.52 | | |
| Accrual, Canadian rules | $2,005.48 | $12,000.00 | $12,000.00 | $9,994.52 |

On top of that, the rules change every year, a growing company can be forced from one method to the other, and invoices get corrected, credited and paid late. The app keeps track of all of it, sales tax included.

> This is a demonstration, not tax advice. The companies, customers and invoices are made up.

**Contents:** [Run it](#run-it) · [Things to try](#things-to-try) · [How revenue is decided](#how-revenue-is-decided) · [How it is built](#how-it-is-built) · [Work on the code](#work-on-the-code) · [Left out](#left-out)

## Run it

You need [Docker](https://docs.docker.com/get-started/get-docker/) with Compose.

```sh
git clone https://github.com/dgorshkov/haskell-revenue-booking
cd haskell-revenue-booking
docker compose up
```

Then open <http://localhost:3000>. The first start compiles everything, which can take ten minutes or more. Later starts take seconds.

| To | Run |
|---|---|
| stop it | `docker compose down` |
| start over with fresh demo data | `docker compose down --volumes`, then `docker compose up` |
| use a newer version of the code | `docker compose up --build` |

There are two other ways to run it: [without Docker](#work-on-the-code), to change the code, and [on a server](docs/deploy.md), with NixOS or on AWS.

## Things to try

The database starts with four companies, and invoices from 2019 on.

| Company | Method | What it shows |
|---|---|---|
| Fernhill Design | Cash | A job done in December and paid in February counts in the second year. |
| Plainsail Software | Accrual | Yearly plans paid up front: income that is not earned yet waits, but not beyond the next year. |
| Quickstep Systems | Cash, then accrual | It outgrows the limit for cash in 2025 and has to switch. |
| Tamarack Software | Accrual, in Canada | Plans of up to three years: income waits until it is earned. |

1. **See a company switch.** Open the revenue page of Quickstep Systems and compare 2024 with 2025.
2. **Go back in time.** Set "As it stood on" to June 30, 2025, to see the report as it was known then.
3. **Cross a tax date.** Issue an invoice for IT services in Washington that start on September 30, 2025, and another for October 1. Only the second is taxed.
4. **Outgrow the cash method.** On the invoices page of Fernhill Design, generate 2024 with sales of $200M. From 2025 on, it may not use cash any more.

<img src="docs/revenue.png" width="640" alt="The revenue page of Quickstep Systems for 2025, the year in which it has to switch from cash to accrual">

## How revenue is decided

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

- **Who may use cash:** in the US, a corporation whose average receipts over the three years before stay within a limit, $31M in 2025. In Canada, no corporation.
- **What counts as paid:** in the US, a payment that has fallen due counts as well, even if the money has not arrived. In Canada, only money that has.

When the method changes from one year to the next, some income would be counted twice and some never. The app works out the difference and books it as an adjustment, in the US over up to four years.

**The rules are data, not code.** There is one file per country and year, from 2019 to 2027, and each rule names its source: [`backend/rules`](backend/rules). [docs/rules.md](docs/rules.md) describes them in words, with sales tax, weak spots, and how to add a year or a country.

## How it is built

```mermaid
flowchart LR
    browser["<b>frontend/</b><br/>React and Redux<br/>Shows the answers"]
    subgraph backend["backend/ (Haskell)"]
        app["<b>src/App</b><br/>HTTP API and storage"]
        booking["<b>src/Booking</b><br/>Accounting, as<br/>pure functions"]
    end
    rules[/"<b>backend/rules</b><br/>One JSON file per<br/>country and year"/]
    db[("<b>Postgres</b><br/>Events, only ever<br/>added to")]

    browser <-- "REST" --> app
    app <--> booking
    app <--> db
    rules -- "read and checked<br/>at the start" --> app
```

- **Everything that happens to an invoice is stored as an event.** A trigger in Postgres refuses to change or delete one. The state of an invoice and every report are worked out from the events, so they cannot get out of step, and any earlier report can be shown again.
- **The accounting needs no database and no clock.** Start reading at [`Recognition.hs`](backend/src/Booking/Recognition.hs), which answers one question: how much of this invoice has been counted by the end of a given day? Then [`Books.hs`](backend/src/Booking/Books.hs) picks the method for each year and adjusts for changes.
- **The backend decides, the frontend shows.** The API sends the answers, the reasons, and even the list of actions that are possible on an invoice. The TypeScript types are generated from the Haskell types.
- **Two people can work at once.** A change names the version it is based on, and is refused when somebody else was faster. Invoice numbers have no gaps.

An invoice goes through these states:

```mermaid
stateDiagram-v2
    direction LR
    [*] --> Draft
    Draft --> Issued: issue
    Issued --> Issued: part payment, credit, or corrected version
    Issued --> Settled: nothing left to pay
    Settled --> Issued: corrected to a higher price
    Issued --> Void: only if nothing was paid or credited
```

A draft counts nowhere. Issuing gives the invoice its number and fixes its tax, and a corrected version works the tax out again. A void invoice keeps its number and its history, but counts nowhere.

## Work on the code

You need GHC 9.10 and cabal (both from [GHCup](https://www.haskell.org/ghcup/)), Node 22, and Postgres with its client library (`libpq-dev` on Debian).

**1. The backend**, on <http://localhost:8080>. It fills an empty database with the demo companies.

```sh
createdb revenue_booking
cd backend
cabal update
DATABASE_URL=postgres:///revenue_booking cabal run revenue-booking
```

**2. The frontend**, in a second terminal. Open <http://localhost:5173>. It passes requests on to the backend.

```sh
cd frontend
npm ci
npm run dev
```

**3. The checks.** The integration tests create and drop databases of their own.

```sh
cd backend
cabal test spec
TEST_DATABASE_URL=postgres:///postgres cabal test integration
```

```sh
cd frontend
npm run typecheck && npm run lint && npm test
```

After changing a type in the API, generate the TypeScript types again, or CI fails:

```sh
cd backend
cabal run -v0 typescript > ../frontend/src/api/types.ts
```

| Setting | Of the | Default |
|---|---|---|
| `DATABASE_URL` | backend | `postgres://localhost/revenue_booking` |
| `PORT` | backend | `8080` |
| `API_URL` | frontend, in development | `http://localhost:8080` |

Besides examples, some of which come from the regulations, the tests check properties on random invoices:

- Once an invoice is settled, its bookings add up to its price, to the cent, under both methods.
- Whatever changes of method a company goes through, every settled invoice is counted exactly once.
- What the API offers as possible actions is what it accepts.

## Left out

- **Logins and permissions.** Anyone who can reach the app can use it.
- **Closing a year.** Correcting an old invoice changes the report of its year. "As it stood on" still shows the old answer.
- **Income tax itself**, and much of the detail of sales tax. [docs/rules.md](docs/rules.md#left-out) has the list.
