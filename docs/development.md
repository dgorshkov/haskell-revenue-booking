# Development

You need GHC 9.10 and cabal (both from [GHCup](https://www.haskell.org/ghcup/)), Node 22, and Postgres with its client library (`libpq-dev` on Debian).

## Run it without Docker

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

## Tests and checks

The integration tests create and drop databases of their own.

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

## Settings

| Setting | Of the | Default |
|---|---|---|
| `DATABASE_URL` | backend | `postgres://localhost/revenue_booking` |
| `PORT` | backend | `8080` |
| `API_URL` | frontend, in development | `http://localhost:8080` |
