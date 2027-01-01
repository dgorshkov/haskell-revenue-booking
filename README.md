# Revenue booking

Which year does an invoice count in? It depends on the accounting method, on the rules of that year, and on what happened to the invoice along the way. This demo stores everything that happens to an invoice, keeps the rules as data, and works out each year's revenue from the two.

![The revenue page for 2025, the year in which a company has to switch from cash to accrual](docs/revenue.png)

> This is a demonstration, not tax advice. The companies, customers and invoices are made up.

## Start it

```sh
docker compose up
```

Then open <http://localhost:3000>. The first start compiles the backend and its dependencies, which can take ten minutes or more. The database is filled with four companies and eight years of invoices:

| Company | What it shows |
|---|---|
| Fernhill Design | A small studio on the cash method: a job done in December and paid in February counts in the second year. |
| Plainsail Software | Yearly plans paid up front, on accrual: income that is not earned yet waits, but not beyond the next year. |
| Quickstep Systems | Wants the cash method, but outgrows the limit in 2025. It has to switch, and the difference is spread over four years. |
| Tamarack Software | A Canadian company with plans of up to three years. It may not use cash at any size, and its income waits until it is earned. |

Things to try:

- On the revenue page of Quickstep Systems, compare 2024 with 2025.
- Set "As it stood on" to June 30, 2025, to see the report as it was known then.
- Issue an invoice for work in Washington that starts on September 30, 2025, and another for October 1. Only the second is taxed for IT services.
- Open an invoice of Tamarack Software for a customer in Quebec (QC): GST and QST are worked out side by side.
- Generate 2024 for Fernhill Design with sales of $200M. From 2025 on, it may not use cash any more.

## The rules

One file per year and country, in [`backend/rules`](backend/rules), from 2019 to 2027. Each rule names its source, and each file says what changed.

### United States

- **Who may use cash.** A corporation may, while its average receipts over the three years before stay within a limit: $26M in 2019, $33M in 2027.
- **Accrual.** Income counts when the work is done, the payment falls due or the money arrives, whichever is first.
- **Prepayments.** Income that is not earned yet may wait until the end of the next year.
- **Change of method.** What would be counted twice or never is worked out and adjusted: an increase over four years, a decrease at once. If the company goes back to cash before the four years are over, the rest counts at once.
- **Sales tax.** Cloud software and IT services in California, Maryland, Washington and Chicago. The rate can change in the middle of a year. Depending on the place, the start of the service or the due date decides. In some places and years the rate is 0%.

### Canada

- **Who may use cash.** No corporation, whatever its size.
- **Accrual.** Income counts when the work is done, or when the money arrives before that. Money that is only due does not count.
- **Prepayments.** Income that is not earned yet may wait until it is, however many years that takes.
- **Sales tax.** HST in Ontario and Nova Scotia, GST in Quebec, British Columbia, Manitoba and Alberta. Quebec adds its QST, and British Columbia and Manitoba tax cloud software on top. Most rates go by the date of the invoice.
- **What changed.** Nova Scotia's HST went from 15% to 14% in April 2025. Manitoba started to tax cloud software in January 2026. No other change to these rules turned up, and none is announced for 2027 as of December 2026.

Three of the sources are weaker than the rest. The tax agency's page on accounting methods is written for the self-employed, and applying it to corporations is a reading of it. Its bulletin on prepayments is from 1988 and archived. The rate of the QST comes from a summary by PwC, not from Revenu Québec.

### Another year or country

A new year is a new file. A new country is a new folder, as long as its rules fit the same shape: who may use cash, what counts as received, how long prepayments may wait, how adjustments are spread, and tax rates by place and date.

### Left out

- Income tax itself, and US companies with audited financial statements, which follow another rule for prepayments.
- Local sales tax, registration thresholds, exemptions, and transition rules for contracts signed before a rate changed.
- In Canada: the other provinces and territories, customers abroad, small suppliers, and Manitoba's condition that the payment was also made before 2026. Unbilled work is valued at its price.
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

## On a server

The server is described with [NixOS](https://nixos.org): nginx, the backend as a user with few rights, and Postgres. From that one description come a module for a NixOS machine and an image for EC2. You need Linux on x86-64, and [Nix](https://nixos.org/download) with flakes turned on.

```sh
nix run .#emulate keep     # launch it on an emulator of AWS, and have a look around
nix build .#ami            # the disk image for EC2 (Linux with KVM)
nix flake check            # all tests, in virtual machines (Linux with KVM)
```

| | |
|---|---|
| [`nix/server.nix`](nix/server.nix) | The NixOS module, `services.revenue-booking` |
| [`nix/ec2.nix`](nix/ec2.nix) | What is different on EC2: the address of the database comes from user data and its password from Parameter Store, and there is no way to log in |
| [`deploy/main.tf`](deploy/main.tf) | One instance, its role and security groups, and Postgres in RDS, for OpenTofu |

An instance holds no data, so an update is a new image and a new instance.

What the tests show:

- **The module** is tested in two virtual machines: one is the server, the other uses it over the network. The data is still there after a restart.
- **The image** is the very file that would be uploaded. It is booted in a virtual machine with a stand-in for the metadata service of EC2, then thrown away and booted afresh with the same database.
- **The launch** runs the files of OpenTofu against [Floci](https://github.com/floci-io/floci). It gives the instance a role that is checked, a real Postgres and a real network, but it starts a container with the same NixOS configuration, not the image. It records the security groups without enforcing them.

To launch it on AWS, with [credentials](https://docs.aws.amazon.com/cli/latest/userguide/cli-chap-configure.html) for an account, and `us-east-1` as its region:

```sh
nix build .#ami
nix run github:NixOS/amis#upload-ami -- --ebs-direct --prefix revenue-booking- --image-info result/nix-support/image-info.json
cd deploy
tofu init
tofu apply -var image=ami-…                          # the id that the upload printed
tofu apply -var image=ami-… -var password_version=2  # later: a new password for the database
```

This has not been done yet: nothing here has run on AWS itself. The site also needs a certificate for HTTPS before anyone uses it for real.

The emulator gives its containers full rights over Docker's machine, because systemd needs them. Run it only where that is fine.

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
