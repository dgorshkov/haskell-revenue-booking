# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

Event-sourced invoices and yearly revenue reports that follow real US and Canadian tax rules. Haskell backend, React frontend, Postgres, and Nix for the server image. [README.md](README.md) explains the domain and the design, [docs/rules.md](docs/rules.md) the tax rules, and [docs/development.md](docs/development.md) the setup.

## Commands

GHC 9.10.3 and cabal 3.16 (from GHCup), Node 22, Postgres 16, and the Debian packages `libpq-dev` and `libgmp-dev`. Without the second one, nothing links (`cannot find -lgmp`).

Backend, from `backend/` (the programs and tests read `rules/` and `db/` from the current folder):

```sh
cabal build all
cabal test spec                                  # unit and property tests, no database
cabal run spec -- --match "Recognition"          # only the specs whose path contains this
TEST_DATABASE_URL=postgres:///postgres cabal test integration    # makes and drops a database for each test
TEST_DATABASE_URL=postgres:///postgres cabal run integration -- --match "invoices"
DATABASE_URL=postgres:///revenue_booking cabal run revenue-booking    # port 8080
cabal run -v0 typescript > ../frontend/src/api/types.ts          # after any change to a type in the API
```

CI turns warnings into errors. To do the same, put this in `backend/cabal.project.local`, which git ignores:

```
package revenue-booking
  ghc-options: -Werror
```

Frontend, from `frontend/`:

```sh
npm ci
npm run dev                                      # port 5173, sends /api to localhost:8080
npm run typecheck && npm run lint && npm test
npx vitest run src/format.test.ts                # one file
npx vitest run -t "shows drafts first"           # by name
```

Everything together: `docker compose up` (port 3000), `nix flake check` (all tests, then the server and the EC2 image in virtual machines; needs KVM), `nix run .#emulate` (a deployment to an emulator of AWS; needs Docker). CI runs all of these, on pull requests only.

## Architecture

`backend/src/Booking` is the accounting, as pure functions. Only `RuleFiles.hs` reads from disk, and nothing there uses the database or the clock. `backend/src/App` is everything else: the routes of the API (`Api.hs`), how they are answered (`Server.hs`), storage, and the texts of error messages (`Problem.hs`).

**A change to an invoice** goes through `changeInvoice` in `App/Server.hs`: lock the company's row, replay the history, compare the version (the number of events) with the one the client sent, then `decide` (`Booking/Invoice/Decide.hs`) turns the command into one event or an `InvoiceError`. Sample data goes through `decide` too.

A new invoice has no version yet, so `createInvoice` has the client send a UUID with its request instead (`requestId`). The same request again gets the invoice from the first time. With other contents it is a conflict, and the form (`useNewInvoice.ts`) repeats the first request before it saves what was changed.

**A report** is worked out from all events of a company each time. `Recognition.hs` says how much of one invoice is recognized by the end of a day (`recognizedThrough`). `Books.hs` goes through the years from the company's first, because the method of each year depends on the receipts of earlier ones (`MethodDecision.hs`), and a switch leaves an adjustment that is spread over later years (`MethodChange.hs`). `Report.hs` puts that into the form the API returns. No total is stored.

**Rules are data**: `backend/rules/<jurisdiction>/<year>.json`, checked at startup. A year without a file is an error and never falls back to another year. Haskell code never asks which country it is; a difference between countries is a field in `Booking/Rules.hs`. Sales tax is the exception to "worked out each time": it is fixed in the event when the invoice is issued.

**The frontend calculates no revenue.** It shows what the API returns, including which buttons an invoice gets (`actions`). All requests are in `src/api/api.ts` (RTK Query), and every mutation invalidates the one tag, `Books`. Filters and the chosen year live in the URL.

**The look** is Mantine with the colours and layout of Mercury's demo. `src/Look.tsx` is the theme, for light and dark, and the only place with colours. `src/Shell.tsx` is the sidebar and the bar around every page, and `src/ui.tsx` has the shared parts (`Section`, `DataTable`, `Form` and its fields). What Mantine's props cannot say goes in a CSS module next to the component. Nothing is loaded from other servers, the font included.

## Things to know

- Names follow [docs/glossary.md](docs/glossary.md): one word for each thing, in the code, the API, the pages and the docs.
- Events are stored as JSON and can never be updated, not even by a migration: a trigger refuses it. Every old form has to stay readable, and `Plain` rejects unknown fields, so renaming or removing a field of an event breaks old data, as does adding one that is not `Maybe`. The events are in `Booking/Invoice/Event.hs`. `LineTaxes` in `Content.hs` next to it shows how an old form is read, and `test/stored-events.json` has one event of each kind in its stored form. Companies are ordinary rows and can be migrated, as in `db/002-prepayments.sql`.
- Files in `backend/db` run once each, by name. Add a new one instead of changing one that exists.
- Every event has two times: `on`, the day it applies to, and `recordedAt`, when it was entered. "As it stood on" filters by `recordedAt`.
- The server does not know the person's day, so requests carry it (`on`). `latestToday` and `earliestToday` in `App/Today.hs` are for checking dates and for what nobody asked for.
- Money is whole cents everywhere, also in JSON and rule files (`3300000000` is $33M). `Money` has no `Num` instance on purpose: use `<>`, `minus` and `share`. Tax rates are in basis points.
- `"CA"` is Canada as a jurisdiction and California as a region.
- `NoFieldSelectors` and `OverloadedRecordDot` are on: write `invoice.content`, not `content invoice`. JSON instances come from `deriving via Plain` or `Tagged` (`Booking/Json.hs`).
- A new type in the API also has to be added to the lists in `backend/app/typescript/Main.hs`. A new module goes in `revenue-booking.cabal`, and a new spec in `test/Spec.hs` too.
- The Nix build of the backend takes only the folders listed in `nix/backend.nix`, and Nix sees only files that git tracks, so `git add` new ones first.
- Frontend tests go through the whole app with `open(path, answers)` from `src/test/open.tsx`, against a fake `fetch` with the answers in `src/test/examples.ts`. Today is always June 15, 2026 there. `chooseCompany` changes the company.
- Commits put failing tests first, then the change, and name the issue, like `(#78)`.
