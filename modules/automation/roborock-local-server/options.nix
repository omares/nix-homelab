{ lib, pkgs, ... }:
let
  inherit (lib) mkEnableOption mkOption types;
in
{
  options.mares.automation.roborock-local-server = {
    enable = mkEnableOption "Roborock local server";

    package = mkOption {
      type = types.package;
      default = pkgs.callPackage ../../../packages/roborock-local-server.nix { };
      description = "The roborock-local-server package.";
    };

    openFirewall = mkOption {
      type = types.bool;
      default = true;
      description = "Whether to open the firewall for the HTTPS and MQTT TLS ports.";
    };

    stackFqdn = mkOption {
      type = types.str;
      description = "Hostname served to the robot. Must start with `api-`.";
    };

    bindAddress = mkOption {
      type = types.str;
      default = "0.0.0.0";
      description = "IP address the HTTPS and MQTT TLS listeners bind to.";
    };

    httpsPort = mkOption {
      type = types.port;
      default = 555;
      description = "Port for the HTTPS API listener.";
    };

    mqttTlsPort = mkOption {
      type = types.port;
      default = 8881;
      description = "Port for the MQTT TLS listener.";
    };

    region = mkOption {
      type = types.enum [
        "us"
        "eu"
        "cn"
        "ru"
      ];
      default = "eu";
      description = "Roborock region advertised to the robot.";
    };

    timezone = mkOption {
      type = types.nullOr types.str;
      default = null;
      example = "Europe/Berlin";
      description = "Timezone returned to the robot. Defaults to the region default when null.";
    };

    protocolAuthEnabled = mkOption {
      type = types.bool;
      default = true;
      description = "Whether app/Home Assistant logins are accepted (UI toggles reset on restart).";
    };

    newConnectionsEnabled = mkOption {
      type = types.bool;
      default = true;
      description = "Whether new device connections are accepted (UI toggles reset on restart).";
    };

    listenerMode = mkOption {
      type = types.enum [
        "local_tls"
        "external_tls"
      ];
      default = "local_tls";
      description = ''
        `local_tls`: the server terminates TLS with the certificate in certDirectory.
        `external_tls`: a reverse proxy terminates TLS and forwards plain HTTP/TCP;
        the listeners are then only reachable from trustedProxies.
      '';
    };

    advertisedHttpsPort = mkOption {
      type = types.nullOr types.port;
      default = null;
      example = 443;
      description = "HTTPS port advertised to clients when a proxy maps it. Defaults to httpsPort.";
    };

    advertisedMqttTlsPort = mkOption {
      type = types.nullOr types.port;
      default = null;
      example = 8883;
      description = "MQTT TLS port advertised to clients when a proxy maps it. Defaults to mqttTlsPort.";
    };

    trustedProxies = mkOption {
      type = types.listOf types.str;
      default = [ ];
      example = [ "10.10.22.103" ];
      description = ''
        IPv4 addresses of reverse proxies. Their X-Forwarded-For is trusted and, during onboarding,
        MQTT logins from them are accepted. Required for `external_tls`.
      '';
    };

    certDirectory = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = "Path to ACME certificate directory containing fullchain.pem and key.pem. Required for `local_tls`.";
    };

    certGroup = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = "Group that can read the certificates in certDirectory. Required for `local_tls`.";
    };

    protocolLoginEmail = mkOption {
      type = types.str;
      description = "Email used together with the PIN for Home Assistant/app logins.";
    };

    passwordHashFile = mkOption {
      type = types.path;
      description = "Path to file with the admin password hash (pbkdf2_sha256$...), loaded via systemd LoadCredential.";
    };

    sessionSecretFile = mkOption {
      type = types.path;
      description = "Path to file with the admin session secret (at least 24 characters), loaded via systemd LoadCredential.";
    };

    protocolLoginPinHashFile = mkOption {
      type = types.path;
      description = "Path to file with the protocol login PIN hash (pbkdf2_sha256$...), loaded via systemd LoadCredential.";
    };
  };
}
