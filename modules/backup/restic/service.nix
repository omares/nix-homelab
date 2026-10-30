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

  # Runs only after a successful backup and prune, a failed run leaves the old timestamp behind
  writeMetrics =
    name:
    let
      unit = "restic-backups-${name}.service";
      file = "${monitoring.textfileDirectory}/restic-${name}.prom";
    in
    pkgs.writeShellScript "restic-${name}-metrics" ''
      set -eu
      start=$(${pkgs.systemd}/bin/systemctl show -P InactiveExitTimestamp --timestamp=unix ${unit})
      now=$(${pkgs.coreutils}/bin/date +%s)
      out=$(${pkgs.coreutils}/bin/mktemp ${file}.XXXXXX)
      cat > "$out" <<EOF
      # HELP restic_backup_last_success_timestamp_seconds When the last backup and prune succeeded.
      # TYPE restic_backup_last_success_timestamp_seconds gauge
      restic_backup_last_success_timestamp_seconds{backup="${name}"} $now
      # HELP restic_backup_duration_seconds How long the last successful run took.
      # TYPE restic_backup_duration_seconds gauge
      restic_backup_duration_seconds{backup="${name}"} $((now - ''${start#@}))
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
      repository = "sftp:truenas-backup:${job.repoPath}";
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

    # "+" runs it as root, the textfile directory isn't writable by the restic user
    systemd.services = lib.mkIf monitoring.enable (
      lib.mapAttrs' (
        name: _:
        lib.nameValuePair "restic-backups-${name}" {
          serviceConfig.ExecStartPost = [ "+${writeMetrics name}" ];
        }
      ) cfg.jobs
    );
  };
}
