# Thresholds and durations are relaxed on purpose: notify when something is really broken, not on
# blips like a reboot or a slow service start.
let
  mkRule =
    {
      uid,
      title,
      expr,
      evaluator,
      threshold,
      for,
      summary,
    }:
    {
      inherit uid title for;
      condition = "C";
      # A query without results means nothing is broken; an unreachable Prometheus must not flap
      noDataState = "OK";
      execErrState = "KeepLast";
      annotations.summary = summary;
      data = [
        {
          refId = "A";
          datasourceUid = "prometheus-main";
          relativeTimeRange = {
            from = 600;
            to = 0;
          };
          model = {
            refId = "A";
            inherit expr;
            instant = true;
            range = false;
          };
        }
        {
          refId = "C";
          datasourceUid = "__expr__";
          relativeTimeRange = {
            from = 0;
            to = 0;
          };
          model = {
            refId = "C";
            type = "threshold";
            expression = "A";
            conditions = [
              {
                evaluator = {
                  type = evaluator;
                  params = [ threshold ];
                };
              }
            ];
          };
        }
      ];
    };

  # Scrypted manages the retention of its recording disks itself
  localFilesystems = ''fstype!~"tmpfs|ramfs|squashfs|overlay|nfs.*|efivarfs|fuse.*", mountpoint!~"/mnt/scrypted-.*"'';
in
[
  {
    orgId = 1;
    name = "homelab";
    folder = "Homelab";
    interval = "1m";
    rules = map mkRule [
      {
        uid = "host-down";
        title = "Host down";
        expr = ''up{job="node"}'';
        evaluator = "lt";
        threshold = 1;
        for = "10m";
        summary = "{{ $labels.instance }} is not reachable";
      }
      {
        uid = "service-down";
        title = "Service down";
        expr = "probe_success";
        evaluator = "lt";
        threshold = 1;
        for = "15m";
        summary = "{{ $labels.service }} does not answer on {{ $labels.instance }}";
      }
      {
        uid = "unit-failed";
        title = "Systemd unit failed";
        expr = ''node_systemd_unit_state{state="failed"} == 1'';
        evaluator = "gt";
        threshold = 0;
        for = "15m";
        summary = "{{ $labels.name }} failed on {{ $labels.instance }}";
      }
      {
        uid = "backup-stale";
        title = "Backup stale";
        expr = "time() - restic_backup_last_success_timestamp_seconds";
        evaluator = "gt";
        threshold = 172800;
        for = "1h";
        summary = "Backup {{ $labels.backup }} on {{ $labels.instance }} has not succeeded for 2 days";
      }
      {
        uid = "backup-check-stale";
        title = "Backup check stale";
        expr = "time() - restic_check_last_success_timestamp_seconds";
        evaluator = "gt";
        # Two missed monthly checks
        threshold = 6912000;
        for = "1h";
        summary = "Repository check {{ $labels.backup }} on {{ $labels.instance }} has not succeeded for 80 days";
      }
      {
        uid = "disk-full";
        title = "Disk almost full";
        expr = "1 - node_filesystem_avail_bytes{${localFilesystems}} / node_filesystem_size_bytes{${localFilesystems}}";
        evaluator = "gt";
        threshold = 0.9;
        for = "1h";
        summary = "{{ $labels.mountpoint }} on {{ $labels.instance }} is over 90% full";
      }
    ];
  }
]
