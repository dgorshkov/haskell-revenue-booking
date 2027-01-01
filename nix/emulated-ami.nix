# What the emulator starts in place of the AMI. `./result | docker load` loads it.
{
  bash,
  config,
  dockerTools,
}:
let
  system = config.system.build.toplevel;
in
dockerTools.streamLayeredImage {
  name = "revenue-booking-ami";
  tag = "latest";
  maxLayers = 100;
  extraCommands = ''
    mkdir -p bin etc root run sbin tmp var
    ln -s ${system}/init sbin/init
    ln -s ${bash}/bin/sh bin/sh
  '';
  config.Env = [ "PATH=${system}/sw/bin:/bin" ];
}
