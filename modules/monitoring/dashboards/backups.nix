{ lib }:
let
  inherit (import ./lib.nix { inherit lib; })
    datasource
    targets
    steps
    mkStat
    ;

  loki = {
    type = "loki";
    uid = "loki-main";
  };

  lastSuccess = "max by (instance, backup) (restic_backup_last_success_timestamp_seconds)";
  lastCheck = "max by (instance, backup) (restic_check_last_success_timestamp_seconds)";
  # The unit name carries the job, map it to the backup label of the textfile metrics
  unitFailed =
    kind:
    ''max by (instance, backup) (label_replace(node_systemd_unit_state{name=~"restic-${kind}-.+\\.service", state="failed"}, "backup", "$1", "name", "restic-${kind}-(.+)\\.service"))'';

  # Monthly checks, first Sundays are 28 or 35 days apart: one missed month is late, two are red
  checkAgeThresholds = [
    [
      "green"
      null
    ]
    [
      "orange"
      3456000
    ]
    [
      "red"
      6912000
    ]
  ];

  # Daily backups: older than a day is late, older than two days is missed
  ageThresholds = [
    [
      "green"
      null
    ]
    [
      "orange"
      93600
    ]
    [
      "red"
      172800
    ]
  ];

  failedCell = [
    {
      id = "mappings";
      value = [
        {
          type = "value";
          options = {
            "0" = {
              text = "no";
              color = "green";
            };
            "1" = {
              text = "yes";
              color = "red";
            };
          };
        }
      ];
    }
    {
      id = "custom.cellOptions";
      value.type = "color-text";
    }
  ];

  byName = name: properties: {
    matcher = {
      id = "byName";
      options = name;
    };
    inherit properties;
  };
in
{
  uid = "backups";
  title = "Backup jobs";
  tags = [
    "backup"
    "restic"
  ];
  editable = false;
  refresh = "5m";
  schemaVersion = 39;
  time = {
    from = "now-7d";
    to = "now";
  };

  links = [
    {
      title = "Proxmox Backup Server";
      type = "link";
      url = "/d/pbs/proxmox-backup-server";
      icon = "dashboard";
    }
  ];

  templating.list = [
    {
      name = "backup";
      label = "Job";
      type = "query";
      inherit datasource;
      query = {
        query = "label_values(restic_backup_last_success_timestamp_seconds, backup)";
        refId = "backup";
      };
      includeAll = true;
      multi = true;
      allValue = ".+";
      current = {
        text = "All";
        value = "$__all";
      };
      refresh = 2;
    }
  ];

  panels = [
    (mkStat {
      id = 1;
      title = "Jobs";
      x = 0;
      w = 8;
      expr = "count(${lastSuccess})";
      thresholds = [
        [
          "blue"
          null
        ]
      ];
    })
    (mkStat {
      id = 2;
      title = "Oldest last success";
      x = 8;
      w = 8;
      expr = "max(time() - ${lastSuccess})";
      unit = "s";
      thresholds = ageThresholds;
    })
    (mkStat {
      id = 3;
      title = "Failed units";
      x = 16;
      w = 8;
      expr = "count(${unitFailed "(?:backups|check)"} == 1) or vector(0)";
      thresholds = [
        [
          "green"
          null
        ]
        [
          "red"
          1
        ]
      ];
    })

    {
      id = 4;
      title = "Jobs";
      type = "table";
      inherit datasource;
      gridPos = {
        h = 8;
        w = 24;
        x = 0;
        y = 4;
      };
      targets =
        targets
          {
            format = "table";
            instant = true;
          }
          [
            { expr = "time() - ${lastSuccess}"; }
            { expr = "max by (instance, backup) (restic_backup_duration_seconds)"; }
            { expr = unitFailed "backups"; }
            { expr = "time() - ${lastCheck}"; }
            { expr = unitFailed "check"; }
          ];
      transformations = [
        {
          id = "merge";
          options = { };
        }
        {
          id = "organize";
          options = {
            excludeByName.Time = true;
            indexByName = {
              backup = 0;
              instance = 1;
              "Value #A" = 2;
              "Value #B" = 3;
              "Value #C" = 4;
              "Value #D" = 5;
              "Value #E" = 6;
            };
            renameByName = {
              backup = "Job";
              instance = "Host";
              "Value #A" = "Last success";
              "Value #B" = "Duration";
              "Value #C" = "Unit failed";
              "Value #D" = "Last check";
              "Value #E" = "Check failed";
            };
          };
        }
      ];
      fieldConfig = {
        defaults = { };
        overrides = [
          (byName "Last success" [
            {
              id = "unit";
              value = "dtdurations";
            }
            {
              id = "thresholds";
              value = steps ageThresholds;
            }
            {
              id = "custom.cellOptions";
              value.type = "color-background";
            }
          ])
          (byName "Last check" [
            {
              id = "unit";
              value = "dtdurations";
            }
            {
              id = "thresholds";
              value = steps checkAgeThresholds;
            }
            {
              id = "custom.cellOptions";
              value.type = "color-background";
            }
          ])
          (byName "Duration" [
            {
              id = "unit";
              value = "s";
            }
          ])
          (byName "Unit failed" failedCell)
          (byName "Check failed" failedCell)
        ];
      };
      options.sortBy = [
        {
          displayName = "Last success";
          desc = true;
        }
      ];
    }

    {
      id = 5;
      title = "Logs";
      type = "logs";
      datasource = loki;
      gridPos = {
        h = 16;
        w = 24;
        x = 0;
        y = 12;
      };
      targets = [
        {
          refId = "A";
          datasource = loki;
          expr = ''{unit=~"restic-(backups|check)-(''${backup:pipe})\\.service"}'';
        }
      ];
      options = {
        showTime = true;
        showLabels = false;
        wrapLogMessage = true;
        enableLogDetails = true;
        sortOrder = "Descending";
      };
    }
  ];
}
