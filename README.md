# Revenue booking

An exercise in building a full-stack app for a finance domain, with real rules and sources:

- **The domain** is revenue recognition: which year does an invoice count in, under the tax rules of the US and Canada from 2019 to 2027? [The problem](#the-problem)
- **Event sourcing** models it. What happens to an invoice is stored as events that never change, and everything else is worked out from them. [How](#event-sourcing)
- **Haskell and React** share the work. The accounting is pure Haskell functions behind a REST API, and the React frontend shows what they answer. [How](#haskell-for-the-domain-react-for-the-screen)
- **Nix** makes it reproducible, from the compiler to the disk image of the server, and tests the result in virtual machines. [How](#nix-for-reproducibility)

It is not a product and not tax advice. The companies, customers and invoices are made up.

**Use it:** [Run it](#run-it) · [Things to try](#things-to-try) · [Work on the code](#work-on-the-code) · [The rules](docs/rules.md) · [On a server](docs/deploy.md) · [Left out](#left-out)

## The problem

Take a three-year plan for $36,000, sold and paid on November 1, 2024. Which year's revenue is it? That depends on the method and the country:

| Counts in | 2024 | 2025 | 2026 | 2027 |
|---|--:|--:|--:|--:|
| Cash method | $36,000.00 | | | |
| Accrual, US rules | $2,005.48 | $33,994.52 | | |
| Accrual, Canadian rules | $2,005.48 | $12,000.00 | $12,000.00 | $9,994.52 |

A company does not simply choose. In the US, one that grows beyond a limit has to give up the cash method, and the limit changes nearly every year. At the switch, some income would be counted twice and some never, so the difference has to be worked out and spread over up to four years. Meanwhile, invoices are corrected, credited and paid late, and sales tax changes in the middle of a year.

That makes it a good exercise: the rules are precise, they change over time, and being off by a cent is wrong. [docs/rules.md](docs/rules.md) explains them.

<img src="docs/revenue.png" width="640" alt="The revenue page of Quickstep Systems for 2025, the year in which it has to switch from cash to accrual">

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

### Event sourcing

Accounting has always worked like this: nothing in the books is erased, and a mistake is put right with another entry. So an invoice is not a row that gets updated, but a list of events: drafted, issued, paid, credited, and so on.

```mermaid
flowchart LR
    request["<b>Command</b><br/>Record a payment"]
    decide{"<b>decide</b><br/>Is that possible?"}
    refused["Refused,<br/>with a reason"]
    events[("<b>Events</b><br/>in Postgres")]
    state["<b>Invoice</b><br/>as it is now"]
    reports["<b>Reports</b><br/>for any year"]

    request --> decide
    decide -- no --> refused
    decide -- "yes: a new event" --> events
    events -- replay --> state
    events -- "replay, then count" --> reports
    state -- "what decide knows" --> decide
```

Three functions carry most of it, and none of them touches a database:

```haskell
decide    :: Context -> Day -> Command -> Maybe Invoice -> Either InvoiceError Event
replay    :: [Recorded] -> Either ReplayError Invoice
countedBy :: Method -> LiveInvoice -> Day -> Money
```

What this brings:

- **Reports from the past.** Each event has two dates: the day it applies to, and the moment it was entered. Leaving out what was entered later gives any report as it stood on an earlier day.
- **Nothing gets out of step.** No balance or total is stored, so none can be wrong. A trigger in Postgres refuses to change or delete an event.
- **Two people can work at once.** A change names the version it is based on, and is refused when somebody else was faster.

What it costs: a report reads all events of a company, and events in an old format have to stay readable forever. Only invoices are stored this way. Companies are ordinary rows.

### Haskell for the domain, React for the screen

- **Pure accounting.** [`backend/src/Booking`](backend/src/Booking) knows no database and no clock, and [`backend/src/App`](backend/src/App) is the thin layer around it. Start reading at [`Recognition.hs`](backend/src/Booking/Recognition.hs), which answers one question: how much of this invoice has been counted by the end of a given day? Then [`Books.hs`](backend/src/Booking/Books.hs) picks the method for each year, and [`Invoice.hs`](backend/src/Booking/Invoice.hs) has the events.
- **Rules as data.** There is [one JSON file per country and year](backend/rules), and each rule names its source. They are checked when the backend starts.
- **Properties, not only examples.** The tests make up random invoices and check what must always hold. Once an invoice is settled, its bookings add up to its price, to the cent, under both methods. Whatever changes of method a company goes through, every settled invoice is counted exactly once.
- **One source of truth.** The frontend calculates no revenue. The API sends it the answers, the reasons, and even the list of actions that are possible on an invoice. Its TypeScript types are generated from the Haskell types, and CI fails when they differ.

### Nix for reproducibility

[`flake.lock`](flake.lock) pins one revision of nixpkgs, and with it the compiler, the libraries, Postgres, nginx and the operating system. The npm packages are pinned by `package-lock.json`. From that, [`flake.nix`](flake.nix) builds the backend, the frontend, a NixOS module, and a disk image for EC2.

`nix flake check` builds all of it, runs the tests, and boots the server and the image in virtual machines. CI does the same for every pull request. [docs/deploy.md](docs/deploy.md) has the details.

Docker Compose and the setup by hand are there for convenience. They pin the versions of the Haskell and npm packages, but not everything below them.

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

## Left out

- **Logins and permissions.** Anyone who can reach the app can use it.
- **Closing a year.** Correcting an old invoice changes the report of its year. "As it stood on" still shows the old answer.
- **Income tax itself**, and much of the detail of sales tax. [docs/rules.md](docs/rules.md#left-out) has the list.
