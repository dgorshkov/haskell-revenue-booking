# The disk of an EC2 instance. NixOS has an image for this of its own, but that one comes
# with the sources of NixOS, to change the server from inside, which is not for this one.
{
  config,
  lib,
  pkgs,
}:
import "${pkgs.path}/nixos/lib/make-disk-image.nix" {
  inherit config lib pkgs;
  name = "revenue-booking-ami";
  baseName = "revenue-booking";
  format = "vpc";
  partitionTableType = "legacy+gpt";
  copyChannel = false;
  # In MiB. It grows to the size of the instance's disk.
  diskSize = 3 * 1024;
}
