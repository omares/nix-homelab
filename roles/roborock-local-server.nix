{
  config,
  nodeCfg,
  mares,
  ...
}:
let
  restartUnits = [ "roborock-local-server.service" ];
in
{
  imports = [
    ../modules/automation/roborock-local-server
    ../modules/backup/restic
  ];

  sops-vault.items = [
    "local-roborock"
    "restic"
  ];

  # The config with these secrets is rendered on service start.
  sops.secrets.roborock-password_hash = { inherit restartUnits; };
  sops.secrets.roborock-session_secret = { inherit restartUnits; };
  sops.secrets.roborock-pin_hash = { inherit restartUnits; };

  # proxy-01 terminates TLS for HTTPS (vhost) and MQTT (tlsStreams in nodes.nix).
  mares.automation.roborock-local-server = {
    enable = true;
    stackFqdn = "api-lrr.${mares.infrastructure.proxy.domain}";
    bindAddress = nodeCfg.host;
    listenerMode = "external_tls";
    trustedProxies = [ mares.infrastructure.nodes.proxy-01.host ];
    advertisedHttpsPort = 443;
    advertisedMqttTlsPort = 8883;
    # Set to true only while onboarding a vacuum: a trusted proxy lets any client behind it claim one.
    newConnectionsEnabled = false;

    # Only a login identifier for Home Assistant/app logins together with the PIN.
    protocolLoginEmail = "roborock@${mares.infrastructure.proxy.domain}";
    passwordHashFile = config.sops.secrets.roborock-password_hash.path;
    sessionSecretFile = config.sops.secrets.roborock-session_secret.path;
    protocolLoginPinHashFile = config.sops.secrets.roborock-pin_hash.path;
  };

  # Onboarding state (device keys, MQTT credentials, inventory); losing it means re-onboarding.
  mares.backup.restic = {
    enable = true;
    sshKeyFile = config.sops.secrets.restic-ssh_private_key.path;

    jobs.local-roborock = {
      repoPath = "local-roborock";
      passwordFile = config.sops.secrets.restic-local-roborock_repo_key.path;
      paths = [ "/var/lib/private/roborock-local-server" ];
      exclude = [
        "/var/lib/private/roborock-local-server/config.toml"
        "/var/lib/private/roborock-local-server/runtime/*.log*"
        "/var/lib/private/roborock-local-server/runtime/*.jsonl*"
        "/var/lib/private/roborock-local-server/runtime/plugin_proxy_cache"
      ];
      timerConfig = {
        OnCalendar = "*-*-* 03:45:00";
      };
    };
  };
}
