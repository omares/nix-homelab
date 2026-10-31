{
  config,
  ...
}:
let
  dumpDir = "/mnt/postgres-data/dumps";
  databases = [
    "hass"
    "prowlarr"
    "radarr"
    "sonarr"
    "jellyseerr"
    "atuin"
  ];
  dumpServices = map (db: "postgresqlBackup-${db}.service") databases;
in
{
  imports = [
    ../modules/backup/restic
  ];

  sops-vault.items = [ "restic" ];

  # Only produces the dumps, history and retention live in restic. Uncompressed custom format so
  # restic can deduplicate between nights and compress itself.
  services.postgresqlBackup = {
    enable = true;
    inherit databases;
    location = dumpDir;
    compression = "none";
    pgdumpOptions = "-Fc -Z0";
    # Started by the restic job below
    startAt = [ ];
  };

  mares.backup.restic = {
    enable = true;
    sshKeyFile = config.sops.secrets.restic-ssh_private_key.path;

    jobs.postgres = {
      # "postgres" next to it holds the files of the old pg_dump NFS backup
      repoPath = "postgres-restic";
      passwordFile = config.sops.secrets.restic-postgres_repo_key.path;
      paths = [ dumpDir ];
      # The previous night's dumps, already in the repository
      exclude = [ "*.prev.sql" ];
      timerConfig = {
        OnCalendar = "*-*-* 02:15:00";
      };
    };
  };

  # A failed dump fails the backup, so it shows up as a stale backup on the dashboard
  systemd.services.restic-backups-postgres = {
    requires = dumpServices;
    after = dumpServices;
  };
}
