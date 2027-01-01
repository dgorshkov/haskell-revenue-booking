{
  description = "Revenue booking";

  inputs.nixpkgs.url = "https://channels.nixos.org/nixos-26.11/nixexprs.tar.xz";

  outputs =
    { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};

      ec2 = nixpkgs.lib.nixosSystem {
        modules = [
          { nixpkgs.hostPlatform = system; }
          self.nixosModules.default
          ./nix/ec2.nix
        ];
      };
    in
    {
      packages.${system} = {
        backend = pkgs.callPackage ./nix/backend.nix { };
        frontend = pkgs.callPackage ./nix/frontend.nix { };
        ami = pkgs.callPackage ./nix/ami.nix { inherit (ec2) config; };
        emulated-ami = pkgs.callPackage ./nix/emulated-ami.nix {
          inherit (ec2.extendModules { modules = [ ./nix/container.nix ]; }) config;
        };
        emulate = pkgs.writeShellApplication {
          name = "emulate";
          runtimeInputs = [
            pkgs.curl
            (pkgs.opentofu.withPlugins (providers: [ providers.hashicorp_aws ]))
          ];
          runtimeEnv = {
            FILES = ./deploy;
            IMAGE = self.packages.${system}.emulated-ami;
          };
          text = builtins.readFile ./deploy/emulate.sh;
        };
      };

      nixosModules.default = import ./nix/server.nix {
        inherit (self.packages.${system}) backend frontend;
      };

      checks.${system} = {
        inherit (self.packages.${system}) backend frontend;
        server = pkgs.callPackage ./nix/server-test.nix { server = self.nixosModules.default; };
        ami = pkgs.callPackage ./nix/ami-test.nix { inherit (self.packages.${system}) ami; };
      };

      formatter.${system} = pkgs.nixfmt;
    };
}
