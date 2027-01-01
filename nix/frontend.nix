# The files for the browser.
{
  lib,
  buildNpmPackage,
  importNpmLock,
}:
buildNpmPackage {
  name = "revenue-booking-frontend";
  src = lib.fileset.toSource {
    root = ../frontend;
    fileset = lib.fileset.gitTracked ../frontend;
  };
  # Reads the hashes from package-lock.json, so there is none to keep up to date here.
  npmDeps = importNpmLock { npmRoot = ../frontend; };
  npmConfigHook = importNpmLock.npmConfigHook;

  doCheck = true;
  checkPhase = ''
    npm run typecheck
    npm test
  '';
  installPhase = "cp -r dist $out";
}
