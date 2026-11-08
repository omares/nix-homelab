{
  config,
  lib,
  mares,
  ...
}:

let
  cfg = config.mares.networking.proxy-nginx;

  proxyNodes = lib.filterAttrs (_: node: node.proxy != null) config.mares.infrastructure.nodes;

  # Generate list of ACME order-renew services for all proxy vhosts
  acmeOrderRenewServices = lib.mapAttrsToList (
    name: nodeCfg: "acme-order-renew-${nodeCfg.proxy.fqdn}.service"
  ) proxyNodes;

  mkVhost = name: nodeCfg: {
    acmeRoot = null;
    enableACME = true;
    forceSSL = nodeCfg.proxy.ssl;
    locations =
      lib.genAttrs nodeCfg.proxy.denyLocations (_: {
        extraConfig = "deny all;";
      })
      // {
        "/" = {
          proxyPass = "${nodeCfg.proxy.protocol}://${
            nodeCfg.dns.fqdn or nodeCfg.host
          }:${toString nodeCfg.proxy.port}";
          proxyWebsockets = nodeCfg.proxy.websockets;
          extraConfig = ''
            # required when the target is also TLS server with multiple hosts
            proxy_ssl_server_name on;

            # required when the server wants to use HTTP Authentication
            proxy_pass_header Authorization;
          ''
          + nodeCfg.proxy.extraConfig;
        };
      };
    serverName = "${nodeCfg.proxy.fqdn}";
    serverAliases = map (
      subdomain: "${subdomain}.${toString config.mares.infrastructure.proxy.domain}"
    ) (nodeCfg.proxy.subdomains);
  };

  tlsStreams = lib.concatLists (
    lib.mapAttrsToList (
      _: nodeCfg: map (stream: stream // { inherit nodeCfg; }) nodeCfg.proxy.tlsStreams
    ) proxyNodes
  );

  mkTlsStream =
    {
      listenPort,
      port,
      nodeCfg,
    }:
    let
      certDir = config.security.acme.certs.${nodeCfg.proxy.fqdn}.directory;
    in
    ''
      server {
        listen ${toString listenPort} ssl;
        ssl_certificate ${certDir}/fullchain.pem;
        ssl_certificate_key ${certDir}/key.pem;
        ssl_protocols TLSv1.2 TLSv1.3;
        proxy_pass ${nodeCfg.host}:${toString port};
      }
    '';

in
{
  options.mares.networking.proxy-nginx = {
    enable = lib.mkEnableOption "Nginx proxy configuration";
  };

  config = lib.mkIf cfg.enable {
    networking.firewall = {
      allowedTCPPorts = [
        80
        443
      ]
      ++ map (stream: stream.listenPort) tlsStreams;
    };

    services.nginx = {
      enable = true;
      enableReload = true;
      proxyResolveWhileRunning = true;
      recommendedBrotliSettings = true;
      recommendedGzipSettings = true;

      recommendedProxySettings = true;
      recommendedTlsSettings = true;
      recommendedOptimisation = true;

      # One JSON line per request into the journal, Alloy ships it to Loki. /dev/log is hidden by
      # PrivateDevices, so the journal socket is used directly. Query strings are left
      # out ($uri, not $request_uri), they can carry tokens.
      # Requests from mon-01 (exporters, Blackbox probes) are ~3/4 of all lines and already
      # covered by Prometheus, so they are not logged.
      commonHttpConfig = ''
        log_format json_access escape=json '{"vhost":"$host","method":"$request_method","uri":"$uri","status":$status,"bytes":$body_bytes_sent,"request_time":$request_time,"upstream_time":"$upstream_response_time","client":"$remote_addr","user_agent":"$http_user_agent"}';
        map $remote_addr $log_access {
          ${mares.infrastructure.nodes.mon-01.host} 0;
          default 1;
        }
        access_log syslog:server=unix:/run/systemd/journal/dev-log,tag=nginx_access,nohostname json_access if=$log_access;
      '';

      resolver.addresses = [
        mares.infrastructure.nodes.dns-03.host
        mares.infrastructure.nodes.dns-04.host
      ];
      virtualHosts = lib.mapAttrs mkVhost proxyNodes;
      streamConfig = lib.concatMapStrings mkTlsStream tlsStreams;
    };

    # Ensure nginx waits for ACME order-renew services to complete.
    # This prevents a race condition where nginx starts with minica-generated
    # self-signed certs before the real Let's Encrypt certs are fetched,
    # which can cause key mismatch errors if state is partially deleted.
    systemd.services.nginx = {
      after = acmeOrderRenewServices;
      wants = acmeOrderRenewServices;
      # nginx-config-reload normally applies config changes on deploy, but it's disabled below.
      # Reload nginx itself when its config changes instead.
      reloadTriggers = [ config.environment.etc."nginx/nginx.conf".source ];
    };

    # Don't start nginx-config-reload on boot/deploy. It should only run
    # when ACME services trigger it after certificate renewals.
    # This prevents a race condition during deploy where all ACME services
    # start simultaneously and trigger nginx-config-reload, causing timeouts.
    systemd.services.nginx-config-reload.wantedBy = lib.mkForce [ ];
  };
}
