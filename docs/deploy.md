# Deploying

The server is described in NixOS: nginx, the backend running as an unprivileged user, and Postgres. You can use it as a module on your own NixOS machine, or build an EC2 image from it.

You'll need x86-64 Linux and [Nix](https://nixos.org/download) with flakes enabled.

I haven't run this on real AWS yet, only on an emulator. Before using it for anything real, you'd also want HTTPS and some kind of login.

## NixOS

Import `nixosModules.default` from the flake and enable it:

```nix
services.revenue-booking.enable = true;
```

This sets up a local Postgres as well. To use another database, point `databaseUrlFile` at a file with its address. The options are in [`nix/server.nix`](../nix/server.nix).

## Trying it on an AWS emulator

```sh
nix run .#emulate keep
```

This needs Docker. It runs the same OpenTofu files as a real deployment, but against [Floci](https://github.com/floci-io/floci). Without `keep`, it tests the app, changes the database password, checks that the data survived, and cleans up. With `keep`, it waits before cleaning up so you can look around.

Careful: the emulator's containers get full access to the machine Docker runs on, because systemd needs it.

## AWS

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

The setup is in [`deploy/main.tf`](../deploy/main.tf), and the EC2-specific parts of the server are in [`nix/ec2.nix`](../nix/ec2.nix). Instances don't hold any data, so to update one you build a new image and replace it.

You'll need [AWS credentials](https://docs.aws.amazon.com/cli/latest/userguide/cli-chap-configure.html) with the region set to `us-east-1`, and a machine with KVM to build the image. AWS will charge you for this.

Build the image and upload it, which prints an AMI id:

```sh
nix build .#ami
nix run github:NixOS/amis#upload-ami -- --ebs-direct --prefix revenue-booking- --image-info result/nix-support/image-info.json
```

Then launch it with that id. The address is printed at the end.

```sh
cd deploy
tofu init
tofu apply -var image=ami-…
```

To change the database password later, raise `password_version`. This replaces the instance but keeps the data.

```sh
tofu apply -var image=ami-… -var password_version=2
```

To remove everything, **including the database, with no final snapshot**:

```sh
tofu destroy -var image=ami-…
```

## What's tested

`nix flake check` needs KVM and runs two VM tests. The first sets up the NixOS module on one machine, uses it from another, and checks that the data survives a restart. The second boots the actual EC2 image with a fake metadata service, then throws it away and boots a fresh one against the same database.

The emulator run covers the OpenTofu files, the IAM role, Postgres and the network. It starts a container with the same NixOS config, though, not the image itself, and it doesn't enforce security groups.
