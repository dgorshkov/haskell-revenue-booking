# The app as a NixOS service: nginx in front, the backend behind it, and a database.
{ backend, frontend }:
{ lib, ... }:
{
  options.services.revenue-booking.enable = lib.mkEnableOption "the revenue booking app";
}
