{
  config,
  lib,
  pkgs,
  mares,
  ...
}:
let
  port = 10019;
  exporter = pkgs.callPackage ../packages/pbs-exporter.nix { };
in
{
  imports = [
    ../modules/monitoring
  ];

  sops-vault.items = [ "pbs" ];

  sops.secrets.pbs-monitoring_token.restartUnits = [ "pbs-exporter.service" ];

  systemd.services.pbs-exporter = {
    description = "Prometheus exporter for Proxmox Backup Server";
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    wantedBy = [ "multi-user.target" ];

    environment = {
      # Through the proxy, which serves a valid certificate for PBS
      PBS_ENDPOINT = mares.infrastructure.nodes.pbs-01.proxy.url;
      # API token monitoring@pbs!exporter with the Audit role
      PBS_USERNAME = "monitoring@pbs";
      PBS_API_TOKEN_NAME = "exporter";
      PBS_API_TOKEN_FILE = "/run/credentials/pbs-exporter.service/pbs-token";
      PBS_LISTEN_ADDRESS = "127.0.0.1:${toString port}";
    };

    serviceConfig = {
      ExecStart = lib.getExe exporter;
      LoadCredential = [ "pbs-token:${config.sops.secrets.pbs-monitoring_token.path}" ];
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
      job = "pbs";
      targets = [ "localhost:${toString port}" ];
    }
  ];
}
