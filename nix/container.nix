# The EC2 server as a container, for an emulator that has no virtual machines.
{
  lib,
  modulesPath,
  pkgs,
  ...
}:
{
  imports = [ "${modulesPath}/virtualisation/docker-image.nix" ];

  # The emulator sets up the network from outside, and uses these to do so.
  networking.useDHCP = false;
  networking.enableIPv6 = false;
  networking.resolvconf.enable = false;
  environment.systemPackages = [
    pkgs.curl
    pkgs.iproute2
    pkgs.iptables
    pkgs.socat
  ];

  # The emulator tells the container where to find it in place of AWS.
  systemd.services.revenue-booking-database.serviceConfig.PassEnvironment = "AWS_ENDPOINT_URL";

  # There is no disk, and no configuration to change from inside.
  fileSystems = lib.mkForce { };
  boot.growPartition = lib.mkForce false;
  system.installer.channel.enable = false;
}
