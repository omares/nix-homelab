{ lib, ... }:
{
  options.mares.notification.ntfy = {
    enable = lib.mkEnableOption "ntfy push notification server";

    bindAddress = lib.mkOption {
      type = lib.types.str;
      description = "Address ntfy listens on.";
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 2586;
      description = "HTTP port ntfy listens on.";
    };

    metricsPort = lib.mkOption {
      type = lib.types.port;
      default = 9095;
      description = "Port of the Prometheus metrics endpoint, bound to localhost.";
    };

    openFirewall = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Whether to open the firewall for the ntfy HTTP port.";
    };

    baseUrl = lib.mkOption {
      type = lib.types.str;
      example = "https://ntfy.example.com";
      description = "Public facing URL clients use to reach ntfy.";
    };

    environmentFile = lib.mkOption {
      type = lib.types.path;
      description = "Environment file with NTFY_AUTH_USERS, NTFY_AUTH_TOKENS and NTFY_AUTH_ACCESS.";
    };
  };
}
