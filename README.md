# Revenue booking

This is an exercise in building a full-stack app for a finance domain. The backend is Haskell, the frontend is React, invoices are event-sourced, and Nix builds the whole thing reproducibly, up to the server image. I made the main design decisions and [steered Claude Code](#how-i-steered-claude-code), which wrote the code.

The domain is revenue recognition: deciding which year an invoice counts in. Book the same invoices differently and a year's revenue can come out very different, and with it the profit and the tax owed for that year.

The rules are the real US and Canadian ones for 2019 to 2027, with links to the sources. The companies and invoices are made up, and none of this is tax advice.

## The problem

Say a SaaS company sells a three-year subscription for $36,000. It starts on November 1, 2024, and the customer pays for all of it that day. Which year's revenue is that?

| Counts in | 2024 | 2025 | 2026 | 2027 |
|---|--:|--:|--:|--:|
| Cash method | $36,000.00 | | | |
| Accrual, US rules | $2,005.48 | $33,994.52 | | |
| Accrual, Canadian rules | $2,005.48 | $12,000.00 | $12,000.00 | $9,994.52 |

With the cash method you count money when it arrives. With accrual you count it as you provide the service, and countries disagree about how long you can put off the rest. In the US it all has to be counted by the end of the following year.

Companies don't always get to pick, either. A US corporation has to stop using cash once its average receipts pass a limit, and that limit goes up most years. When it switches, some invoices would be counted twice and others never, so you have to work out the difference and spread it over up to four years. Add late payments, credits, corrected invoices and sales tax rates that change in July, and it gets interesting.

The details are in [docs/rules.md](docs/rules.md). The words used for all this are in [docs/glossary.md](docs/glossary.md).

## The frontend

<img src="docs/tour.gif" width="800" alt="A walk through the app. Quickstep Systems has to switch from cash to accrual in 2025. An invoice is written, issued and partly settled, and a sales tax rule opens to the invoices it was used on.">

You pick a company at the top of the sidebar. Under it are three pages:

- **Revenue** shows what counted in a year, and why the company was on cash or accrual. Below that you can compare both methods over all the years, open each month, and see which invoices count in a different year from the one they were issued in. Set "As it stood on" to get the report as it looked on an earlier day.
- **Invoices** starts with what's overdue, unpaid, partly settled or still a draft. Each invoice has its own page with the tax on every line item, the years it counts in under both methods, and everything that has happened to it. Payments, credit notes and edits open in a panel at the side, so you can still see the invoice.
- **Rules** has the limits and tax rates for a year, with links to the sources. Open a sales tax rule to see which invoices it was used on.

It works on a phone too, and has a dark mode.

It is built with React, Redux Toolkit Query and [Mantine](https://mantine.dev), and the layout and colors are modeled on [Mercury's demo](https://demo.mercury.com/dashboard). It doesn't calculate any revenue, and it even asks the API which buttons to show on an invoice. After every change it reads the numbers on the screen again. The filters and the chosen year are in the address, so you can bookmark what you're looking at.

## Running it

### With Docker

```sh
git clone https://github.com/dgorshkov/haskell-revenue-booking
cd haskell-revenue-booking
docker compose up
```

Then go to <http://localhost:3000>. The first run compiles all the Haskell dependencies, so give it ten minutes or more.

`docker compose down` stops it. Add `--volumes` to wipe the database too, and you'll get fresh demo data next time. After pulling new code, use `docker compose up --build`.

To run the backend and frontend directly, or to run the tests, see [docs/development.md](docs/development.md).

### With NixOS

You can also run the real server setup locally: NixOS with nginx, the backend as a systemd service, and a separate Postgres. You need x86-64 Linux, Docker, and [Nix](https://nixos.org/download) with flakes enabled.

```sh
nix run .#emulate keep
```

This starts [Floci](https://github.com/floci-io/floci), an AWS emulator, and deploys to it with the same OpenTofu files you'd use for real AWS. It checks that the app works and that the data survives a password change, then prints the address and waits. Press Enter and it removes everything. Be aware that the emulator's containers get full access to the machine Docker runs on, because systemd needs it.

If your machine has KVM, `nix flake check` goes further. It runs all the tests, then boots the server and the EC2 image in virtual machines.

If you already have a NixOS machine, import `nixosModules.default` from the flake and set `services.revenue-booking.enable = true`. That sets up a local Postgres too.

## Things to try

There are four demo companies with invoices going back to 2019. Fernhill Design is a small studio on the cash method. Plainsail Software sells yearly plans and uses accrual. Quickstep Systems starts on cash and outgrows it. Tamarack Software is Canadian and sells plans of up to three years.

- Open Quickstep's revenue page and compare 2024 with 2025, the year it has to switch.
- On the same page, set "As it stood on" to June 30, 2025. You get the report as it looked that day.
- Issue an invoice for IT services in Washington starting September 30, 2025, then another starting October 1. Only the second one is taxed.
- On Fernhill's invoices page, generate 2024 with a net total of $200M. It loses the cash method from 2025.

## How it's built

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

Accountants don't erase entries. If something was wrong, they add another entry that fixes it. Event sourcing works the same way, so it's a natural fit here: an invoice is stored as the list of things that happened to it (drafted, issued, paid, credited...), and its current state is worked out from that list.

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

Most of the logic is in three functions, all pure:

```haskell
decide            :: DecisionContext -> Day -> Command -> Maybe Invoice -> Either InvoiceError Event
replay            :: [RecordedEvent] -> Either ReplayError Invoice
recognizedThrough :: Method -> IssuedInvoice -> Day -> Money
```

Every event records both the day it applies to and when it was entered. That's how "As it stood on" works: it ignores anything entered after that moment. Totals aren't stored anywhere, so they can't drift from the events, and a Postgres trigger blocks updates and deletes on the events table. If two people edit the same invoice, the slower one is told to look again.

There are downsides. Every report reads all of a company's events, and old event formats have to stay readable for good. I only did this for invoices. Companies are ordinary rows.

### Haskell and React

Everything about accounting is in [`backend/src/Booking`](backend/src/Booking), which never touches the database or the clock. [`backend/src/App`](backend/src/App) adds the HTTP API and storage around it. If you want to read the code, start with [`Recognition.hs`](backend/src/Booking/Recognition.hs), which works out how much of an invoice is recognized by the end of a given day, and then [`Books.hs`](backend/src/Booking/Books.hs), which goes through a company's years one by one. [`MethodDecision.hs`](backend/src/Booking/MethodDecision.hs) picks the method of each year, and [`MethodChange.hs`](backend/src/Booking/MethodChange.hs) handles a switch.

The tax rules are [JSON files](backend/rules), one per country and year, so a new year usually doesn't need any Haskell.

Besides the usual examples, there are property tests that generate random invoices. One checks that the revenue entries of a settled invoice always add up to its net total after credit notes, to the cent. Another puts a company through random method changes and checks that every settled invoice is still counted exactly once.

The frontend's TypeScript types are generated from the Haskell ones, and CI fails if they're out of date.

### Nix

[`flake.lock`](flake.lock) pins nixpkgs, which fixes the compiler, libraries, Postgres, nginx and the OS. npm packages come from `package-lock.json`. From those, the flake builds the backend and frontend, the NixOS module, and a disk image for EC2. CI runs `nix flake check` and the emulator on every pull request.

Docker Compose is there so you can try the app without Nix. It's less strict: Haskell and npm packages are pinned, but the base images and system packages can change.

## How I steered Claude Code

Claude Code wrote the code. Left to itself, it would have put invoices in a Postgres table, written the current US rules straight into the code, packed it into Docker images and stopped there, with no tests and no CI.

I asked for this instead:

- **Events, not invoice rows.** Corrections and late entries are normal in accounting. If you overwrite the row, you can't say what the report looked like last June.
- **A rules file per country and year.** Limits and rates change most years, and countries disagree. With the rules in the code, every one of those changes would be a code change.
- **A plain REST API.** The frontend works with invoices, payments and reports. It doesn't need to know that invoices are stored as events.
- **Tests first, and CI from the start.** You can see it in the history: a commit with failing tests, then the one that makes them pass.
- **Nix for deployment.** The server is described in code and its versions are pinned, so CI can boot it and test it. Docker Compose stayed as the easy way to try the app.

## Deploying to AWS

This has only ever run on the emulator, never on real AWS, but everything you'd need is here. The NixOS image goes on an EC2 instance, and the database is Postgres on RDS:

```mermaid
flowchart LR
    people(["Anyone"])
    subgraph aws["AWS, in the default VPC"]
        ec2["<b>EC2 instance</b><br/>nginx and the backend<br/>No data, no way to log in"]
        rds[("<b>RDS</b><br/>Postgres 16<br/>Not public")]
        ssm["<b>Parameter Store</b><br/>Password of the database"]
    end

    people -- "HTTP, port 80" --> ec2
    ec2 -- "events" --> rds
    ec2 -- "reads the password<br/>when it starts" --> ssm
```

The instance holds no data and has no SSH, so you update it by building a new image and replacing it. The database password is generated during the deployment and kept in Parameter Store. It never ends up in the OpenTofu state or the image. [`deploy/main.tf`](deploy/main.tf) has the infrastructure and [`nix/ec2.nix`](nix/ec2.nix) the EC2-specific server config.

With AWS credentials for `us-east-1` and a machine with KVM, a deployment looks like this:

```sh
nix build .#ami
nix run github:NixOS/amis#upload-ami -- --ebs-direct --prefix revenue-booking- --image-info result/nix-support/image-info.json

cd deploy
tofu init
tofu apply -var image=ami-…    # the id printed by the upload
```

`tofu destroy` with the same variable removes it all, database included, without a final snapshot.

The emulator doesn't cover everything. It runs the same NixOS config in a container instead of booting the image (the VM test does that), and it doesn't enforce security groups. For real use you'd also need HTTPS and a login.

## Out of scope

- There's no login. Anyone who can reach the app can use it.
- You can't close a year. If you correct an old invoice, that year's report changes, though "As it stood on" still shows the old version.
- It doesn't calculate income tax, and it leaves out a lot of sales tax detail. There's a list in [docs/rules.md](docs/rules.md#out-of-scope).
