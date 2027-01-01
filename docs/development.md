# Development

You'll need GHC 9.10 and cabal (easiest with [GHCup](https://www.haskell.org/ghcup/)), Node 22, and Postgres with its client library (`libpq-dev` on Debian).

## Running it

Start the backend. It runs on port 8080 and adds the demo companies if the database is empty.

```sh
createdb revenue_booking
cd backend
cabal update
DATABASE_URL=postgres:///revenue_booking cabal run revenue-booking
```

Then start the frontend in another terminal and open <http://localhost:5173>.

```sh
cd frontend
npm ci
npm run dev
```

## Tests

The integration tests need a running Postgres. They create their own databases and drop them afterwards.

```sh
cd backend
cabal test spec
TEST_DATABASE_URL=postgres:///postgres cabal test integration
```

```sh
cd frontend
npm run typecheck && npm run lint && npm test
```

If you change a type in the API, regenerate the TypeScript types, or CI will fail:

```sh
cd backend
cabal run -v0 typescript > ../frontend/src/api/types.ts
```

## Settings

| Variable | Used by | Default |
|---|---|---|
| `DATABASE_URL` | backend | `postgres://localhost/revenue_booking` |
| `PORT` | backend | `8080` |
| `API_URL` | frontend dev server | `http://localhost:8080` |
