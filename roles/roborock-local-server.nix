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
  imports = [ ../modules/automation/roborock-local-server ];

  sops-vault.items = [ "local-roborock" ];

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
}
