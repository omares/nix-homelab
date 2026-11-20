{
  config,
  lib,
  ...
}:
let
  cfg = config.mares.notification.ntfy;
in
{
  config = lib.mkIf cfg.enable {
    networking.firewall.allowedTCPPorts = lib.mkIf cfg.openFirewall [ cfg.port ];

    services.ntfy-sh = {
      enable = true;
      inherit (cfg) environmentFile;
      settings = {
        base-url = cfg.baseUrl;
        listen-http = "${cfg.bindAddress}:${toString cfg.port}";
        behind-proxy = true;
        auth-default-access = "deny-all";
        enable-login = true;
        # iOS cannot receive APNs pushes from self-hosted servers; ntfy.sh only relays a poll request with the message ID
        upstream-base-url = "https://ntfy.sh";

        # Long enough for the phone to still fetch messages after being offline
        cache-duration = "24h";

        attachment-file-size-limit = "15M";
        attachment-total-size-limit = "1G";

        enable-metrics = true;
        metrics-listen-http = "127.0.0.1:${toString cfg.metricsPort}";
      };
    };
  };
}
