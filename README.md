# Revenue booking

Which year does an invoice count in? It depends on the accounting method, on the rules of that year, and on what happened to the invoice along the way. This demo stores everything that happens to an invoice, keeps the rules as data, and works out each year's revenue from the two.

![The revenue page for 2025, the year in which a company has to switch from cash to accrual](docs/revenue.png)

> This is a demonstration, not tax advice. The companies, customers and invoices are made up.

## Start it

```sh
docker compose up
```

Then open <http://localhost:3000>. The first start compiles the backend and its dependencies, which can take ten minutes or more. The database is filled with three companies and eight years of invoices:

| Company | What it shows |
|---|---|
| Fernhill Design | A small studio on the cash method: a job done in December and paid in February counts in the second year. |
| Plainsail Software | Yearly plans paid up front, on accrual: income that is not earned yet waits, but not beyond the next year. |
| Quickstep Systems | Wants the cash method, but outgrows the limit in 2025. It has to switch, and the difference is spread over four years. |

Things to try:

- On the revenue page of Quickstep Systems, compare 2024 with 2025.
- Set "As it stood on" to June 30, 2025, to see the report as it was known then.
- Issue an invoice for work in Washington that starts on September 30, 2025, and another for October 1. Only the second is taxed for IT services.
- Generate 2024 for Fernhill Design with sales of $200M. From 2025 on, it may not use cash any more.

## The rules

One file per year, in [`backend/rules/US`](backend/rules/US), from 2019 to 2027. Each rule names its source, and each file says what changed.

- **Who may use cash.** A corporation may, while its average receipts over the three years before stay within a limit: $26M in 2019, $33M in 2027.
- **Accrual.** Income counts when the work is done, the payment falls due or the money arrives, whichever is first.
- **Prepayments.** Income that is not earned yet may wait until the end of the next year.
- **Change of method.** What would be counted twice or never is worked out and adjusted: an increase over four years, a decrease at once.
- **Sales tax.** Cloud software and IT services in California, Maryland, Washington and Chicago. The rate can change in the middle of a year. Depending on the place, the start of the service or the due date decides. In some places and years the rate is 0%.

A new year is a new file. A new country is a new folder, as long as its rules fit the same shape: a limit for the cash method, a rule for prepayments, a way to spread adjustments, and tax rates by place and date.

### Left out

- Federal income tax itself, state income tax, and companies with audited financial statements, which follow another rule for prepayments.
- Local sales tax, registration thresholds, exemptions, and transition rules for contracts signed before a rate changed.
- Tax shelters, and groups of companies that have to add up their receipts.
- Logins and permissions. Anyone who can reach the app can use it.

## How it is built

```
React + Redux  ──REST──▶  Haskell  ──▶  Postgres
frontend/                 backend/      events, only ever added to
```

**Events inside, plain REST outside.** Postgres holds a list of events for each invoice, and a trigger refuses to change or delete them. The current state and every report are worked out from that list, so nothing can get out of step. The API does not show any of this: the frontend reads invoices and reports, and posts payments and credits.

**The rules of accounting are pure functions.** Everything in [`backend/src/Booking`](backend/src/Booking) works without a database or a clock. [`backend/src/App`](backend/src/App) is the thin layer around it. A good place to start reading is [`Recognition.hs`](backend/src/Booking/Recognition.hs), which answers one question: how much of this invoice has been counted by the end of a given day?

**The frontend calculates no revenue.** It gets the answers, the reasons, and even the list of actions that are possible on an invoice. Its types are generated from the Haskell types, and CI fails when they differ.

**Two people can work at once.** A change names the version it is based on, and is refused when somebody else was faster. Invoice numbers have no gaps.

### Tests

Written before the code. Besides examples, some of which come from the regulations, there are properties that are checked on random invoices:

- Once an invoice is settled, its bookings add up to its price, to the cent, under both methods.
- Whatever changes of method a company goes through, every settled invoice is counted exactly once.
- What the API offers as possible actions is what it accepts.

## Work on it

You need GHC 9.10 and cabal, Node 22, and Postgres with its client library (`libpq-dev` on Debian).

```sh
createdb revenue_booking
cd backend
DATABASE_URL=postgres:///revenue_booking cabal run revenue-booking   # http://localhost:8080

cd frontend
npm install
npm run dev                                                          # http://localhost:5173
```

Tests and checks:

```sh
cd backend
cabal test spec
TEST_DATABASE_URL=postgres:///postgres cabal test integration        # creates and drops its own databases
cabal run -v0 typescript > ../frontend/src/api/types.ts              # after changing a type in the API

cd frontend
npm run typecheck && npm run lint && npm test
```
