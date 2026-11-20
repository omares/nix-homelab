{
  config,
  nodeCfg,
  mares,
  ...
}:
let
  p = config.sops.placeholder;
in
{
  imports = [ ../modules/notification/ntfy ];

  sops-vault.items = [ "ntfy" ];

  # Service users only use their token; service_password_hash is never used to log in.
  # ps5_sniper also reads its topic, approvals from the phone arrive there as replies.
  sops.templates."ntfy-env" = {
    content = ''
      NTFY_AUTH_USERS='omares:${p.ntfy-omares_password_hash}:admin,ps5_sniper:${p.ntfy-service_password_hash}:user,grafana:${p.ntfy-service_password_hash}:user'
      NTFY_AUTH_TOKENS='ps5_sniper:${p.ntfy-ps5_sniper_token},grafana:${p.ntfy-grafana-token}'
      NTFY_AUTH_ACCESS='ps5_sniper:ps5_sniper:rw,grafana:alerts:wo'
    '';
    restartUnits = [ "ntfy-sh.service" ];
  };

  mares.notification.ntfy = {
    enable = true;
    bindAddress = nodeCfg.host;
    baseUrl = "https://ntfy.${mares.infrastructure.proxy.domain}";
    environmentFile = config.sops.templates."ntfy-env".path;
  };
}
