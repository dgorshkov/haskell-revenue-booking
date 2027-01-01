# The server as an EC2 instance. Everything that differs between two instances comes
# from user data, which is a list of settings:
#
#   DATABASE_URL=…                 the address of the database
#   DATABASE_PASSWORD_PARAMETER=…  the parameter in Parameter Store with its password
#   AWS_…=…                        settings for the AWS command line, such as the region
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

      read_settings() {
        token=$(metadata api/token --request PUT --header "X-aws-ec2-metadata-token-ttl-seconds: 60") &&
          user_data=$(metadata user-data --header "X-aws-ec2-metadata-token: $token") || return

        # Settings are read and never run.
        while read -r line; do
          case $line in DATABASE_URL=* | DATABASE_PASSWORD_PARAMETER=* | AWS_*=*) export "$line" ;; esac
        done <<< "$user_data"
        [ -n "''${DATABASE_URL:-}" ]
      }

      read_password() {
        [ -z "''${DATABASE_PASSWORD_PARAMETER:-}" ] ||
          PGPASSWORD=$(aws ssm get-parameter --name "$DATABASE_PASSWORD_PARAMETER" --with-decryption --query Parameter.Value --output text)
      }

      # A new instance can be faster than its metadata or the rights of its role.
      until read_settings; do
        echo "Waiting for user data with a DATABASE_URL." >&2
        sleep 2
      done
      until read_password; do
        echo "Waiting for the password in $DATABASE_PASSWORD_PARAMETER." >&2
        sleep 2
      done

      # Inside the quotes, systemd takes these four characters for its own.
      setting() { printf '%s="%s"\n' "$1" "$(sed 's/[\"$`]/\\&/g' <<< "$2")"; }
      {
        setting DATABASE_URL "$DATABASE_URL"
        setting PGPASSWORD "''${PGPASSWORD:-}"
      } > ${databaseUrlFile}
    '';
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      UMask = "0077";
      StandardError = "journal+console";
    };
  };

  # Nobody can log in, so what goes wrong has to be seen in the console output of the instance.
  # EC2 keeps only the end of that, so the log of requests goes to the journal alone.
  systemd.services.revenue-booking.serviceConfig.StandardError = "journal+console";

  # A server is replaced and never changed, so there is no way in and nothing to change it with.
  services.openssh.enable = lib.mkForce false;
  systemd.services.print-host-key.enable = false;
  services.amazon-ssm-agent.enable = lib.mkForce false;
  virtualisation.amazon-init.enable = false;
  nix.enable = false;
  nix.channel.enable = false;
  documentation.enable = false;
}
