{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.mares.networking.technitium;
  stateDir = "/var/lib/technitium-dns-server";

  configEntries = ''
    # DNS Settings
    POST http://127.0.0.1:5380/api/settings/set
    [FormParams]
    token: {{token}}
    dnsServerDomain: ${cfg.domain}
    forwarders: ${lib.concatStringsSep "," cfg.forwarders}
    forwarderProtocol: Https
    dnssecValidation: true
    serveStale: true
    serveStaleTtl: 259200
    cacheMinimumRecordTtl: 10
    cacheMaximumRecordTtl: 604800
    enableBlocking: true
    blockingType: NxDomain
    blockListUrls: ${lib.concatStringsSep "," cfg.blockLists}
    blockListUpdateIntervalHours: 24
    recursion: AllowOnlyForPrivateNetworks
    preferIPv6: false
    HTTP 200
    [Asserts]
    jsonpath "$.status" == "ok"

    # TLS Configuration
    POST http://127.0.0.1:5380/api/settings/set
    [FormParams]
    token: {{token}}
    enableDnsOverHttp: false
    enableDnsOverHttps: true
    enableDnsOverHttp3: true
    enableDnsOverTls: true
    enableDnsOverQuic: true
    dnsOverHttpsPort: 443
    dnsOverTlsPort: 853
    dnsOverQuicPort: 853
    dnsTlsCertificatePath: cert.pfx
    dnsTlsCertificatePassword:
    HTTP 200
    [Asserts]
    jsonpath "$.status" == "ok"

    # Create ${cfg.zone} Zone
    POST http://127.0.0.1:5380/api/zones/create
    [FormParams]
    token: {{token}}
    zone: ${cfg.zone}
    type: Primary
    catalog: cluster-catalog.${cfg.clusterDomain}
    HTTP *

    # DNSSEC: Sign ${cfg.zone} zone
    POST http://127.0.0.1:5380/api/zones/dnssec/sign
    [FormParams]
    token: {{token}}
    zone: ${cfg.zone}
    algorithm: ECDSA
    curve: P256
    dnsKeyTtl: 86400
    zskRolloverDays: 90
    nxProof: NSEC3
    iterations: 0
    saltLength: 0
    HTTP *

    # DNS Server A Records (dns.${cfg.zone} -> all server addresses)
    # Delete existing records first, then add current ones
    POST http://127.0.0.1:5380/api/zones/records/delete
    [FormParams]
    token: {{token}}
    domain: dns.${cfg.zone}
    zone: ${cfg.zone}
    type: A
    HTTP *

    ${lib.concatMapStringsSep "\n\n" (ip: ''
      POST http://127.0.0.1:5380/api/zones/records/add
      [FormParams]
      token: {{token}}
      domain: dns.${cfg.zone}
      zone: ${cfg.zone}
      type: A
      ipAddress: ${ip}
      ttl: 300
      HTTP *'') cfg.serverAddresses}

    # DNS A Records
    ${lib.concatMapStringsSep "\n\n" (record: ''
      POST http://127.0.0.1:5380/api/zones/records/add
      [FormParams]
      token: {{token}}
      domain: ${record.fqdn}
      zone: ${cfg.zone}
      type: A
      ipAddress: ${record.ip}
      ttl: 3600
      overwrite: true
      HTTP 200
      [Asserts]
      jsonpath "$.status" == "ok"'') cfg.dnsRecords}

    # Wildcard *.${cfg.zone} -> proxy
    POST http://127.0.0.1:5380/api/zones/records/add
    [FormParams]
    token: {{token}}
    domain: *.${cfg.zone}
    zone: ${cfg.zone}
    type: A
    ipAddress: ${cfg.proxyHost}
    ttl: 3600
    overwrite: true
    HTTP 200
    [Asserts]
    jsonpath "$.status" == "ok"

    # Allowed Domains (bypass blocking)
    ${lib.concatMapStringsSep "\n\n" (d: ''
      POST http://127.0.0.1:5380/api/allowed/add
      [FormParams]
      token: {{token}}
      domain: ${d}
      HTTP *'') cfg.allowedDomains}

    # Conditional Forwarders
    ${lib.concatMapStringsSep "\n\n" (fwd: ''
      POST http://127.0.0.1:5380/api/zones/create
      [FormParams]
      token: {{token}}
      zone: ${fwd.zone}
      type: Forwarder
      protocol: Udp
      forwarder: ${fwd.forwarder}
      catalog: cluster-catalog.${cfg.clusterDomain}
      HTTP *'') cfg.conditionalForwarders}

    # Initialize Cluster (idempotent - HTTP * allows already-initialized)
    POST http://127.0.0.1:5380/api/admin/cluster/init
    [FormParams]
    token: {{token}}
    clusterDomain: ${cfg.clusterDomain}
    primaryNodeIpAddresses: ${cfg.nodeIpAddress}
    HTTP *

  '';

  # First boot: login with admin/admin, change password, configure
  bootstrapAccountHurl = pkgs.writeText "bootstrap-account.hurl" ''
    # Login with default credentials
    POST http://127.0.0.1:5380/api/user/login
    [FormParams]
    user: admin
    pass: admin
    HTTP 200
    [Captures]
    token: jsonpath "$.token"
    [Asserts]
    jsonpath "$.status" == "ok"

    # Change password
    POST http://127.0.0.1:5380/api/user/changePassword
    [FormParams]
    token: {{token}}
    pass: admin
    newPass: {{password}}
    HTTP 200
    [Asserts]
    jsonpath "$.status" == "ok"

    ${configEntries}
  '';

  # Versions must match the server version, see https://go.technitium.com/?id=44
  apps = {
    "Advanced Blocking" = "https://download.technitium.com/dns/apps/AdvancedBlockingApp-v11.2.1.zip";
    "Query Logs (Sqlite)" = "https://download.technitium.com/dns/apps/QueryLogsSqliteApp-v9.1.3.zip";
  };

  provisionedLogin = ''
    POST http://127.0.0.1:5380/api/user/login
    [FormParams]
    user: admin
    pass: {{password}}
    HTTP 200
    [Captures]
    token: jsonpath "$.token"
    [Asserts]
    jsonpath "$.status" == "ok"
  '';

  loginCheckHurl = pkgs.writeText "login-check.hurl" provisionedLogin;

  # Update fails if the app is missing and install fails if it exists, so both run and either may fail
  appsHurl = pkgs.writeText "apps.hurl" ''
    ${provisionedLogin}
    ${lib.concatStringsSep "\n" (
      lib.mapAttrsToList (name: url: ''
        POST http://127.0.0.1:5380/api/apps/downloadAndUpdate
        [FormParams]
        token: {{token}}
        name: ${name}
        url: ${url}
        HTTP *

        POST http://127.0.0.1:5380/api/apps/downloadAndInstall
        [FormParams]
        token: {{token}}
        name: ${name}
        url: ${url}
        HTTP *
      '') apps
    )}
  '';

  # Manual re-runs: login with custom password, apply config
  provisionedAccountHurl = pkgs.writeText "provisioned-account.hurl" ''
    ${provisionedLogin}
    ${configEntries}
  '';

  # Wrapper script
  configScript = pkgs.writeShellScript "technitium-configure" ''
    set -euo pipefail

    SECRETS="$CREDENTIALS_DIRECTORY/hurl-secrets"

    # Wait for API
    echo "Waiting for Technitium API..."
    until ${lib.getExe pkgs.curl} -sf http://127.0.0.1:5380/api/user/login >/dev/null 2>&1; do
      sleep 2
    done
    echo "Technitium API ready"

    # Bootstrap only when the provisioned password does not work yet (first boot)
    if ${lib.getExe pkgs.hurl} --secrets-file "$SECRETS" ${loginCheckHurl} >/dev/null; then
      ${lib.getExe pkgs.hurl} --secrets-file "$SECRETS" ${provisionedAccountHurl}
      echo "Configuration applied successfully"
    else
      echo "First boot detected, running setup..."
      ${lib.getExe pkgs.hurl} --secrets-file "$SECRETS" ${bootstrapAccountHurl}
      echo "Setup completed successfully"
    fi

    # Apps are downloaded from download.technitium.com, which can be slow; never block
    # DNS config or deploy activation on it
    ${lib.getExe' pkgs.systemd "systemctl"} start --no-block technitium-apps.service
  '';

  appsScript = pkgs.writeShellScript "technitium-apps" ''
    ${lib.getExe pkgs.hurl} --secrets-file "$CREDENTIALS_DIRECTORY/hurl-secrets" --max-time 900 ${appsHurl} >/dev/null \
      || echo "Warning: installing or updating Technitium apps failed"
  '';
in
{
  config = lib.mkIf (cfg.enable && cfg.clusterRole == "primary") {
    # Bootstrap service - runs on boot, triggers config only if not yet configured
    systemd.services.technitium-bootstrap = {
      description = "Bootstrap Technitium DNS configuration (first boot only)";
      after = [ "technitium-dns-server.service" ];
      requires = [ "technitium-dns-server.service" ];
      wantedBy = [ "multi-user.target" ];

      # Only run if zone file doesn't exist (not yet configured)
      unitConfig = {
        ConditionPathExists = "!${stateDir}/zones/${cfg.zone}.zone";
      };

      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = "${lib.getExe' pkgs.systemd "systemctl"} start --no-block technitium-config.service";
      };
    };

    # Config service - applies Technitium configuration via Hurl
    # Triggered by bootstrap on first boot, or manually via: systemctl start technitium-config
    systemd.services.technitium-config = {
      description = "Configure Technitium DNS via Hurl";
      after = [
        "technitium-dns-server.service"
        "network-online.target"
        "acme-${cfg.domain}.service"
      ];
      requires = [ "technitium-dns-server.service" ];
      wants = [
        "network-online.target"
        "acme-${cfg.domain}.service"
      ];

      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = configScript;
        LoadCredential = "hurl-secrets:${config.sops.secrets.technitium-hurl-secrets.path}";
      };

      restartTriggers = [
        bootstrapAccountHurl
        provisionedAccountHurl
        appsHurl
      ];
    };

    # Started by technitium-config after the DNS configuration is applied
    systemd.services.technitium-apps = {
      description = "Install and update Technitium apps via Hurl";
      after = [ "technitium-config.service" ];
      requires = [ "technitium-dns-server.service" ];

      serviceConfig = {
        Type = "oneshot";
        ExecStart = appsScript;
        LoadCredential = "hurl-secrets:${config.sops.secrets.technitium-hurl-secrets.path}";
      };
    };
  };
}
