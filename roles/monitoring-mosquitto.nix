{
  config,
  lib,
  pkgs,
  nodeCfg,
  ...
}:
let
  port = 9234;
  exporter = pkgs.callPackage ../packages/mosquitto-exporter.nix { };
in
{
  imports = [
    ../modules/monitoring
  ];

  sops-vault.items = [ "mqtt" ];

  # The exporter only reads the password from MQTT_PASS
  sops.templates."mosquitto-exporter-env" = {
    content = ''
      MQTT_PASS=${config.sops.placeholder.mqtt-monitoring_password}
    '';
    restartUnits = [ "mosquitto-exporter.service" ];
  };

  systemd.services.mosquitto-exporter = {
    description = "Prometheus exporter for Mosquitto broker metrics";
    after = [ "mosquitto.service" ];
    wants = [ "mosquitto.service" ];
    wantedBy = [ "multi-user.target" ];

    # The broker only listens on the node address, its certificate is issued for the FQDN
    environment = {
      BROKER_ENDPOINT = "tls://${nodeCfg.dns.fqdn}:${toString config.mares.automation.mosquitto.port}";
      BIND_ADDRESS = "127.0.0.1:${toString port}";
      MQTT_USER = "monitoring";
      MQTT_CLIENT_ID = "mosquitto-exporter";
    };

    serviceConfig = {
      ExecStart = lib.getExe exporter;
      EnvironmentFile = config.sops.templates."mosquitto-exporter-env".path;
      DynamicUser = true;
      Restart = "on-failure";
      RestartSec = 10;
      NoNewPrivileges = true;
      ProtectSystem = "strict";
      ProtectHome = true;
      PrivateTmp = true;
    };
  };

  mares.monitoring.alloy.extraScrapeTargets = [
    {
      job = "mosquitto";
      targets = [ "localhost:${toString port}" ];
    }
  ];
}
