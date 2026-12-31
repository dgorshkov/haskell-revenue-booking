FROM haskell:9.10.3-slim-bookworm AS build
RUN apt-get update && apt-get install -y --no-install-recommends libpq-dev && rm -rf /var/lib/apt/lists/*
WORKDIR /app
# The dependencies take minutes to build, so they get a layer of their own.
COPY cabal.project revenue-booking.cabal ./
RUN cabal update && cabal build exe:revenue-booking --only-dependencies
COPY . .
RUN cabal install exe:revenue-booking --install-method=copy --installdir=/out

FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends libpq5 && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY --from=build /out/revenue-booking /usr/local/bin/revenue-booking
COPY db db
COPY rules rules
USER nobody
EXPOSE 8080
CMD ["revenue-booking"]
