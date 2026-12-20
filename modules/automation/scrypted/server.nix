{
  pkgs,
  lib,
  config,
  ...
}:
let
  cfg = config.mares.automation.scrypted;
  isServer = cfg.cluster.mode == "server";
  hasPlugins = cfg.plugins != [ ];

  plugins = pkgs.callPackage ../../../packages/scrypted/plugins { };

  pluginPackages = map (name: plugins.${name}) cfg.plugins;

  labels = [ "storage" ] ++ cfg.cluster.extraLabels;

  # Stamps live in the volume so a reset volume sideloads everything again
  stampDir = "${cfg.installPath}/volume/sideload-stamps";

  # Redeploying restarts the plugin, so unchanged plugins are skipped. A restart of
  # @scrypted/core makes the server try to reinstall it from npm, which the VM can't reach.
  sideloadPlugin = pkg: ''
    stamp="${stampDir}/${lib.replaceStrings [ "/" ] [ "_" ] pkg.pluginName}"
    if [ "$(cat "$stamp" 2>/dev/null)" = "${pkg}" ]; then
      echo "Skipping ${pkg.pluginName}, unchanged"
    else
      echo "Sideloading ${pkg.pluginName}..."

      # Setup - register plugin metadata
      if ! curl -sf -X POST \
        "https://127.0.0.1:10443/web/component/script/setup?npmPackage=${pkg.pluginName}" \
        -H "Content-Type: application/json" \
        -d @${pkg}/package.json \
        --insecure; then
        echo "  Warning: setup failed for ${pkg.pluginName}"
      fi

      # Deploy - upload plugin zip
      if ! curl -sf -X POST \
        "https://127.0.0.1:10443/web/component/script/deploy?npmPackage=${pkg.pluginName}" \
        -H "Content-Type: application/zip" \
        --data-binary @${pkg}/plugin.zip \
        --insecure; then
        echo "  Warning: deploy failed for ${pkg.pluginName}"
      else
        echo "${pkg}" > "$stamp"
      fi
    fi
  '';

  sideloadScript = pkgs.writeShellScript "scrypted-sideload" ''
    set -euo pipefail

    echo "Waiting for Scrypted API..."
    for i in $(seq 1 30); do
      if curl -sf "https://127.0.0.1:10443/login" --insecure >/dev/null 2>&1; then
        echo "Scrypted API ready"
        break
      fi
      if [ "$i" -eq 30 ]; then
        echo "Timeout waiting for Scrypted API"
        exit 1
      fi
      echo "  Waiting... ($i/30)"
      sleep 2
    done

    mkdir -p "${stampDir}"

    ${lib.concatMapStrings sideloadPlugin pluginPackages}

    echo "Sideload complete"
  '';
in
{
  config = lib.mkIf (cfg.enable && isServer) {
    systemd.services.scrypted = {
      environment = {
        SCRYPTED_CLUSTER_MODE = "server";
        SCRYPTED_CLUSTER_ADDRESS = cfg.cluster.serverAddr;
        SCRYPTED_CLUSTER_LABELS = lib.concatStringsSep "," labels;
      }
      // lib.optionalAttrs hasPlugins {
        SCRYPTED_ADMIN_USERNAME = "admin";
        SCRYPTED_ADMIN_ADDRESS = "127.0.0.1";
      };
    };

    # Detection plugins run on cluster clients and are provisioned there
    mares.automation.scrypted.provisionedPlugins = map (name: plugins.${name}) (
      lib.filter (name: !(lib.elem name cfg.detectionPlugins)) cfg.plugins
    );

    systemd.services.scrypted-sideload = lib.mkIf hasPlugins {
      description = "Sideload Scrypted plugins";
      after = [ "scrypted.service" ];
      requires = [ "scrypted.service" ];
      wantedBy = [ "multi-user.target" ];

      path = [ pkgs.curl ];

      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = sideloadScript;
        User = cfg.user;
        Group = cfg.group;
      };
    };
  };
}
