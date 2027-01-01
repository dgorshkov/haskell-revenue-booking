# On a server

The server is described with [NixOS](https://nixos.org): nginx, the backend as a user with few rights, and Postgres. From that one description come a module for a NixOS machine and an image for EC2.

You need Linux on x86-64, and [Nix](https://nixos.org/download) with flakes turned on.

| To | Run | Also needs |
|---|---|---|
| try it on an emulator of AWS | `nix run .#emulate keep` | Docker |
| build the disk image for EC2 | `nix build .#ami` | KVM |
| run all tests, in virtual machines | `nix flake check` | KVM |

> **Nothing here has run on AWS itself yet.** The site also needs a certificate for HTTPS, and [a login](../README.md#left-out), before anyone uses it for real.

## On a NixOS machine

Import `nixosModules.default` from this flake and turn it on:

```nix
services.revenue-booking.enable = true;
```

The machine gets a Postgres of its own, unless `databaseUrlFile` names a file with the address of another one. See [`nix/server.nix`](../nix/server.nix).

## On AWS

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

An instance holds no data, so an update is a new image and a new instance. [`deploy/main.tf`](../deploy/main.tf) describes all of this for [OpenTofu](https://opentofu.org), and [`nix/ec2.nix`](../nix/ec2.nix) says what is different on EC2.

You need [credentials](https://docs.aws.amazon.com/cli/latest/userguide/cli-chap-configure.html) for an account, with `us-east-1` as its region. This creates resources that cost money.

**1. Build and upload the image.** The upload prints its id, `ami-…`.

```sh
nix build .#ami
nix run github:NixOS/amis#upload-ami -- --ebs-direct --prefix revenue-booking- --image-info result/nix-support/image-info.json
```

**2. Launch it.** It prints the address when it is done.

```sh
cd deploy
tofu init
tofu apply -var image=ami-…
```

**Later: change the password of the database.** This replaces the instance and keeps the data.

```sh
tofu apply -var image=ami-… -var password_version=2
```

**Remove it.** This deletes the database, without a last copy.

```sh
tofu destroy -var image=ami-…
```

## On the emulator

`nix run .#emulate` runs the same OpenTofu files against [Floci](https://github.com/floci-io/floci), uses the app, changes the password, checks that the data is still there, and removes everything. With `keep`, it waits before removing anything, so that you can look around.

The emulator gives its containers full rights over Docker's machine, because systemd needs them. Run it only where that is fine.

## What the tests show

| Test | What is real | What is not |
|---|---|---|
| **The module** | One virtual machine is the server, and another uses it over the network. The data is still there after a restart. | |
| **The image** | The very file that would be uploaded is booted, thrown away, and booted afresh with the same database. | The metadata service of EC2 is a stand-in. |
| **The launch** | The OpenTofu files, a role that is checked, Postgres and the network. | It starts a container with the same NixOS configuration, not the image. Security groups are recorded and not enforced. |
