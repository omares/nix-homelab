{
  lib,
  config,
  pkgs,
  mares,
  ...
}:
let
  cfg = config.mares.backup.restic;
  truenasFqdn = mares.infrastructure.nodes.truenas.dns.fqdn;
  monitoring = config.mares.monitoring.alloy or { enable = false; };
  repository = job: "sftp:truenas-backup:${job.repoPath}";

  # Reads the twelfth of the pack files matching the month, so the whole repo is read once a year.
  # Waits for a running backup or prune instead of failing on its lock.
  checkScript = pkgs.writeShellScript "restic-check" ''
    exec /run/wrappers/bin/restic check --retry-lock 2h \
      --read-data-subset="$(${pkgs.coreutils}/bin/date +%-m)/12"
  '';

  # Runs only after a successful run, a failed run leaves the old timestamp behind
  writeMetrics =
    {
      name,
      unit,
      kind,
      help,
      fileName,
    }:
    let
      file = "${monitoring.textfileDirectory}/${fileName}.prom";
    in
    pkgs.writeShellScript "restic-${kind}-${name}-metrics" ''
      set -eu
      start=$(${pkgs.systemd}/bin/systemctl show -P InactiveExitTimestamp --timestamp=unix ${unit})
      now=$(${pkgs.coreutils}/bin/date +%s)
      out=$(${pkgs.coreutils}/bin/mktemp ${file}.XXXXXX)
      cat > "$out" <<EOF
      # HELP restic_${kind}_last_success_timestamp_seconds ${help}
      # TYPE restic_${kind}_last_success_timestamp_seconds gauge
      restic_${kind}_last_success_timestamp_seconds{backup="${name}"} $now
      # HELP restic_${kind}_duration_seconds How long the last successful run took.
      # TYPE restic_${kind}_duration_seconds gauge
      restic_${kind}_duration_seconds{backup="${name}"} $((now - ''${start#@}))
      EOF
      ${pkgs.coreutils}/bin/chmod 0644 "$out"
      ${pkgs.coreutils}/bin/mv "$out" ${file}
    '';
in
{
  config = lib.mkIf cfg.enable {
    mares.users.restic.enable = true;

    security.wrappers.restic = {
      source = lib.getExe pkgs.restic;
      owner = "restic";
      group = "restic";
      permissions = "500";
      capabilities = "cap_dac_read_search+ep";
    };

    programs.ssh.extraConfig = ''
      Host truenas-backup
        Hostname ${truenasFqdn}
        User restic
        IdentityFile ${cfg.sshKeyFile}
        StrictHostKeyChecking accept-new
        ServerAliveInterval 60
        ServerAliveCountMax 240
    '';

    programs.ssh.knownHosts."${truenasFqdn}" = {
      publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHD/wTi37v0qBLKUZq3oZxAdE9Ikh9nfivOTi0k0R7XE";
    };

    services.restic.backups = lib.mapAttrs (name: job: {
      user = "restic";
      package = pkgs.writeShellScriptBin "restic" ''
        exec /run/wrappers/bin/restic "$@"
      '';
      repository = repository job;
      passwordFile = job.passwordFile;
      paths = job.paths;
      exclude = job.exclude;
      timerConfig = job.timerConfig;
      pruneOpts = job.pruneOpts;
      extraBackupArgs = job.extraBackupArgs;
      backupPrepareCommand = job.backupPrepareCommand;
      backupCleanupCommand = job.backupCleanupCommand;
      initialize = true;
      createWrapper = true;
    }) cfg.jobs;

    systemd.services = lib.mkMerge [
      # "+" runs it as root, the textfile directory isn't writable by the restic user
      (lib.mkIf monitoring.enable (
        lib.mapAttrs' (
          name: _:
          lib.nameValuePair "restic-backups-${name}" {
            serviceConfig.ExecStartPost = [
              "+${
                writeMetrics {
                  inherit name;
                  unit = "restic-backups-${name}.service";
                  kind = "backup";
                  help = "When the last backup and prune succeeded.";
                  fileName = "restic-${name}";
                }
              }"
            ];
          }
        ) cfg.jobs
      ))

      (lib.mapAttrs' (
        name: job:
        lib.nameValuePair "restic-check-${name}" {
          description = "Verify restic repository ${name}";
          after = [ "network-online.target" ];
          wants = [ "network-online.target" ];
          # A deploy must not abort a check that is reading the repository
          restartIfChanged = false;
          # sftp repositories need ssh
          path = [ config.programs.ssh.package ];
          environment = {
            RESTIC_REPOSITORY = repository job;
            RESTIC_PASSWORD_FILE = job.passwordFile;
          };
          serviceConfig = {
            Type = "oneshot";
            User = "restic";
            # check keeps its temporary cache in /tmp
            PrivateTmp = true;
            ExecStart = checkScript;
            ExecStartPost = lib.mkIf monitoring.enable [
              "+${
                writeMetrics {
                  inherit name;
                  unit = "restic-check-${name}.service";
                  kind = "check";
                  help = "When the last repository check succeeded.";
                  fileName = "restic-${name}-check";
                }
              }"
            ];
          };
        }
      ) cfg.jobs)
    ];

    # First Sunday of the month, after the nightly backups
    systemd.timers = lib.mapAttrs' (
      name: _:
      lib.nameValuePair "restic-check-${name}" {
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnCalendar = "Sun *-*-01..07 05:00:00";
          RandomizedDelaySec = "1h";
          Persistent = true;
        };
      }
    ) cfg.jobs;
  };
}
