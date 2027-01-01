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

      nixosModules.default = import ./nix/server.nix {
        inherit (self.packages.${system}) backend frontend;
      };

      checks.${system} = {
        inherit (self.packages.${system}) backend frontend;
        server = pkgs.callPackage ./nix/server-test.nix { server = self.nixosModules.default; };
      };

      formatter.${system} = pkgs.nixfmt;
    };
}
