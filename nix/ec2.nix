# The server as an EC2 instance. Everything that differs between two instances comes
# from user data, which is a list of settings:
#
#   DATABASE_URL_PARAMETER=…  the parameter in Parameter Store with the database's address
#   DATABASE_URL=…            or the address itself, where there is no Parameter Store
#   AWS_…=…                   settings for the AWS command line, such as the region
{
  lib,
  modulesPath,
  pkgs,
  ...
}:
let
  databaseUrlFile = "/run/revenue-booking.env";
in
{
  imports = [ "${modulesPath}/virtualisation/amazon-image.nix" ];

  system.stateVersion = "26.11";

  services.revenue-booking = {
    enable = true;
    inherit databaseUrlFile;
  };

  systemd.services.revenue-booking-database = {
    description = "Find out where the database is";
    requiredBy = [ "revenue-booking.service" ];
    before = [ "revenue-booking.service" ];
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];
    path = [
      pkgs.awscli2
      pkgs.curl
    ];
    script = ''
      metadata() { curl --silent --show-error --fail --max-time 5 "http://169.254.169.254/latest/$1" "''${@:2}"; }

      find_database() {
        token=$(metadata api/token --request PUT --header "X-aws-ec2-metadata-token-ttl-seconds: 60") &&
          settings=$(metadata user-data --header "X-aws-ec2-metadata-token: $token") || return
        set -o allexport
        source /dev/stdin <<< "$settings"
        if [ -n "''${DATABASE_URL_PARAMETER:-}" ]; then
          DATABASE_URL=$(aws ssm get-parameter --name "$DATABASE_URL_PARAMETER" --with-decryption --query Parameter.Value --output text)
        fi
      }

      # A new instance can be faster than its metadata or the rights of its role.
      until find_database; do sleep 2; done
      echo "DATABASE_URL=''${DATABASE_URL:?User data does not say where the database is}" > ${databaseUrlFile}
    '';
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      UMask = "0077";
      StandardOutput = "journal+console";
    };
  };

  # Nobody can log in, so what goes wrong has to be seen in the console output of the instance.
  systemd.services.revenue-booking.serviceConfig.StandardOutput = "journal+console";

  # A server is replaced and never changed, so there is no way in and nothing to change it with.
  services.openssh.enable = lib.mkForce false;
  systemd.services.print-host-key.enable = false;
  services.amazon-ssm-agent.enable = lib.mkForce false;
  virtualisation.amazon-init.enable = false;
  nix.enable = false;
  nix.channel.enable = false;
  documentation.enable = false;
}
