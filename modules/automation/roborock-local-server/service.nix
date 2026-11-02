{
  config,
  lib,
  pkgs,
  utils,
  ...
}:
let
  cfg = config.mares.automation.roborock-local-server;
  stateDir = "/var/lib/roborock-local-server";
  runtimeDir = "/run/roborock-local-server";
  credentialsDir = "/run/credentials/roborock-local-server.service";
  localTls = cfg.listenerMode == "local_tls";
  ports = [
    cfg.httpsPort
    cfg.mqttTlsPort
  ];

  settings = {
    network = {
      stack_fqdn = cfg.stackFqdn;
      listener_mode = cfg.listenerMode;
      bind_host = cfg.bindAddress;
      https_port = cfg.httpsPort;
      mqtt_tls_port = cfg.mqttTlsPort;
      inherit (cfg) region;
    }
    // lib.optionalAttrs (cfg.timezone != null) { inherit (cfg) timezone; }
    // lib.optionalAttrs (cfg.advertisedHttpsPort != null) {
      advertised_https_port = cfg.advertisedHttpsPort;
    }
    // lib.optionalAttrs (cfg.advertisedMqttTlsPort != null) {
      advertised_mqtt_tls_port = cfg.advertisedMqttTlsPort;
    }
    // lib.optionalAttrs (cfg.trustedProxies != [ ]) { trusted_proxies = cfg.trustedProxies; };

    broker = {
      mode = "embedded";
      mosquitto_binary = lib.getExe' pkgs.mosquitto "mosquitto";
    };

    storage.data_dir = stateDir;

    tls = {
      mode = "provided";
    }
    // lib.optionalAttrs localTls {
      cert_file = "${cfg.certDirectory}/fullchain.pem";
      key_file = "${cfg.certDirectory}/key.pem";
    };

    admin = {
      password_hash._secret = "${credentialsDir}/password-hash";
      session_secret._secret = "${credentialsDir}/session-secret";
      protocol_auth_enabled = cfg.protocolAuthEnabled;
      new_connections_enabled = cfg.newConnectionsEnabled;
      protocol_login_email = cfg.protocolLoginEmail;
      protocol_login_pin_hash._secret = "${credentialsDir}/protocol-login-pin-hash";
    };
  };

  # The server has no *_file variants for admin secrets and rewrites its own
  # config (admin toggles), so the final config is rendered into the state dir.
  # The intermediate JSON lives in the runtime dir so a failed conversion
  # never leaves plaintext secrets in persistent state.
  renderConfig = pkgs.writeShellScript "roborock-local-server-render-config" ''
    set -euo pipefail
    umask 077
    ${utils.genJqSecretsReplacementSnippet settings "${runtimeDir}/config.json"}
    ${lib.getExe' pkgs.python313Packages.remarshal "json2toml"} ${runtimeDir}/config.json ${stateDir}/config.toml
    rm ${runtimeDir}/config.json
  '';
in
{
  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = lib.hasPrefix "api-" cfg.stackFqdn;
        message = "mares.automation.roborock-local-server.stackFqdn must start with `api-`.";
      }
      {
        assertion = localTls -> cfg.certDirectory != null && cfg.certGroup != null;
        message = "mares.automation.roborock-local-server: local_tls requires certDirectory and certGroup.";
      }
      {
        assertion = !localTls -> cfg.trustedProxies != [ ];
        message = "mares.automation.roborock-local-server: external_tls requires trustedProxies.";
      }
    ];

    # With external_tls the listeners speak plain HTTP/MQTT, so only the proxies may reach them.
    networking.firewall = lib.mkIf cfg.openFirewall (
      if localTls then
        { allowedTCPPorts = ports; }
      else
        {
          extraCommands = lib.concatMapStrings (
            source:
            lib.concatMapStrings (port: ''
              iptables -A nixos-fw -p tcp -s ${source} --dport ${toString port} -j nixos-fw-accept
            '') ports
          ) cfg.trustedProxies;
        }
    );

    systemd.services.roborock-local-server = {
      description = "Roborock local server";
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];
      wantedBy = [ "multi-user.target" ];

      serviceConfig = {
        ExecStartPre = renderConfig;
        ExecStart = "${lib.getExe cfg.package} serve --config ${stateDir}/config.toml";
        Restart = "on-failure";
        RestartSec = "10s";

        DynamicUser = true;
        SupplementaryGroups = lib.optional localTls cfg.certGroup;
        StateDirectory = "roborock-local-server";
        StateDirectoryMode = "0700";
        RuntimeDirectory = "roborock-local-server";
        RuntimeDirectoryMode = "0700";
        LoadCredential = [
          "password-hash:${cfg.passwordHashFile}"
          "session-secret:${cfg.sessionSecretFile}"
          "protocol-login-pin-hash:${cfg.protocolLoginPinHashFile}"
        ];

        AmbientCapabilities = [ "CAP_NET_BIND_SERVICE" ];
        CapabilityBoundingSet = [ "CAP_NET_BIND_SERVICE" ];
        ProtectSystem = "strict";
        ProtectHome = true;
        PrivateTmp = true;
        NoNewPrivileges = true;
      };
    };
  };
}
