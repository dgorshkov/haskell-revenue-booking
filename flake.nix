{
  description = "Revenue booking";

  inputs.nixpkgs.url = "https://channels.nixos.org/nixos-26.11/nixexprs.tar.xz";

  outputs =
    { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
    in
    {
      packages.${system} = {
        backend = pkgs.callPackage ./nix/backend.nix { };
        frontend = pkgs.callPackage ./nix/frontend.nix { };
      };

      checks.${system} = {
        inherit (self.packages.${system}) backend frontend;
      };

      formatter.${system} = pkgs.nixfmt;
    };
}
