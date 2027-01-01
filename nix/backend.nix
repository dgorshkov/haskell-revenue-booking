# The server, with the rules and database scripts that it reads when it starts.
{
  lib,
  haskell,
  haskellPackages,
  postgresql_16,
  postgresqlTestHook,
}:
let
  source = lib.fileset.toSource {
    root = ../backend;
    fileset = lib.fileset.unions [
      ../backend/revenue-booking.cabal
      ../backend/app
      ../backend/db
      ../backend/integration
      ../backend/rules
      ../backend/src
      ../backend/test
    ];
  };
in
haskell.lib.compose.overrideCabal
  (old: {
    # The integration tests create and drop their own databases on this server.
    testToolDepends = [
      postgresql_16
      postgresqlTestHook
    ];
    preCheck = ''
      export postgresqlTestUserOptions="LOGIN SUPERUSER"
      export TEST_DATABASE_URL="postgres:///postgres"
    '';
    # Of the two programs, only the server is of use outside this repository.
    postInstall = ''
      rm $out/bin/typescript
      mkdir -p $out/share/revenue-booking
      cp -r db rules $out/share/revenue-booking
    '';
    enableSharedExecutables = false;
  })
  (
    haskell.lib.compose.justStaticExecutables (
      haskellPackages.callCabal2nix "revenue-booking" source { }
    )
  )
