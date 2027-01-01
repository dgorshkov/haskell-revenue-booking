# The disk of an EC2 instance. NixOS has an image for this of its own, but that one comes
# with the sources of NixOS, to change the server from inside, which is not for this one.
{
  config,
  jq,
  lib,
  pkgs,
}:
let
  system = config.system.build.toplevel;
in
import "${pkgs.path}/nixos/lib/make-disk-image.nix" {
  inherit config lib pkgs;
  name = "revenue-booking-ami";
  baseName = "revenue-booking";
  format = "raw";
  partitionTableType = "legacy+gpt";
  copyChannel = false;
  # In MiB. It grows to the size of the instance's disk.
  diskSize = 3 * 1024;

  # For the tool that uploads it. The label becomes a part of the image's name, and a name
  # is uploaded only once, so the label changes with what is in the image.
  postVM = ''
    ${lib.getExe jq} --null-input '$ARGS.named' \
      --arg file "$diskImage" \
      --arg label "$(basename ${system} | cut -c 1-12)" \
      --arg system ${pkgs.stdenv.hostPlatform.system} \
      --arg boot_mode legacy-bios \
      > $out/nix-support/image-info.json
  '';
}
