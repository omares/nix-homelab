{ lib }:
let
  inherit (import ./lib.nix { inherit lib; })
    datasource
    targets
    steps
    mkStat
    mkTimeseries
    mkBargauge
    half
    ;

  pbs = ''job="pbs"'';
  # PBS keeps backup groups of deleted guests, only show existing guests that are part of a PVE
  # backup job (pbs-01 itself, templates and archived guests are not)
  activeGuests = ''label_replace(pve_guest_info{template="0"} unless on (id) pve_not_backed_up_info, "vm_id", "$1", "id", ".*/([0-9]+)")'';
  perGuest =
    metric: "max by (datastore, vm_id, vm_name) (${metric}{${pbs}}) and on (vm_id) ${activeGuests}";
  backupAge = "time() - ${perGuest "pbs_snapshot_vm_last_timestamp"}";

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

  byName = name: properties: {
    matcher = {
      id = "byName";
      options = name;
    };
    inherit properties;
  };
in
{
  uid = "pbs";
  title = "Proxmox Backup Server";
  tags = [
    "pbs"
    "backup"
    "prometheus"
  ];
  editable = false;
  refresh = "5m";
  schemaVersion = 39;
  time = {
    from = "now-7d";
    to = "now";
  };

  panels = [
    (mkStat {
      id = 1;
      title = "PBS API";
      x = 0;
      w = 4;
      expr = "max(pbs_up{${pbs}}) or vector(0)";
      thresholds = [
        [
          "red"
          null
        ]
        [
          "green"
          1
        ]
      ];
      mappings = [
        {
          type = "value";
          options = {
            "0" = {
              text = "down";
              color = "red";
            };
            "1" = {
              text = "up";
              color = "green";
            };
          };
        }
      ];
    })
    (mkStat {
      id = 2;
      title = "Oldest last backup";
      x = 4;
      w = 5;
      expr = "max(${backupAge})";
      unit = "s";
      thresholds = ageThresholds;
    })
    (mkStat {
      id = 3;
      title = "Guests backed up";
      x = 9;
      w = 5;
      expr = "count(${perGuest "pbs_snapshot_vm_last_timestamp"})";
      thresholds = [
        [
          "blue"
          null
        ]
      ];
    })
    (mkStat {
      id = 4;
      title = "Last backup not verified";
      x = 14;
      w = 5;
      expr = "count(${perGuest "pbs_snapshot_vm_last_verify"} == 0) or vector(0)";
      thresholds = [
        [
          "green"
          null
        ]
        [
          "orange"
          1
        ]
      ];
    })
    (mkStat {
      id = 5;
      title = "Datastore used";
      x = 19;
      w = 5;
      expr = "max(pbs_used{${pbs}} / pbs_size{${pbs}})";
      unit = "percentunit";
      thresholds = [
        [
          "green"
          null
        ]
        [
          "orange"
          0.8
        ]
        [
          "red"
          0.9
        ]
      ];
    })

    {
      id = 6;
      title = "Backups per guest";
      type = "table";
      inherit datasource;
      gridPos = {
        h = 14;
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
            { expr = backupAge; }
            { expr = perGuest "pbs_snapshot_vm_last_verify"; }
            { expr = perGuest "pbs_snapshot_vm_count"; }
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
              vm_name = 0;
              vm_id = 1;
              datastore = 2;
              "Value #A" = 3;
              "Value #B" = 4;
              "Value #C" = 5;
            };
            renameByName = {
              vm_name = "Guest";
              vm_id = "ID";
              datastore = "Datastore";
              "Value #A" = "Last backup";
              "Value #B" = "Verified";
              "Value #C" = "Snapshots";
            };
          };
        }
      ];
      fieldConfig = {
        defaults = { };
        overrides = [
          (byName "Last backup" [
            {
              id = "unit";
              value = "s";
            }
            {
              id = "decimals";
              value = 0;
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
          (byName "Verified" [
            {
              id = "mappings";
              value = [
                {
                  type = "value";
                  options = {
                    "0" = {
                      text = "no";
                      color = "orange";
                    };
                    "1" = {
                      text = "ok";
                      color = "green";
                    };
                  };
                }
              ];
            }
            {
              id = "custom.cellOptions";
              value.type = "color-text";
            }
          ])
        ];
      };
      options.sortBy = [
        {
          displayName = "Last backup";
          desc = true;
        }
      ];
    }

    (mkBargauge {
      id = 7;
      title = "Datastore usage";
      gridPos = half 0 18;
      queries = [
        {
          expr = "max by (datastore) (pbs_used{${pbs}} / pbs_size{${pbs}})";
          legendFormat = "{{datastore}}";
        }
      ];
      unit = "percentunit";
      min = 0;
      max = 1;
      thresholds = [
        [
          "green"
          null
        ]
        [
          "orange"
          0.8
        ]
        [
          "red"
          0.9
        ]
      ];
    })
    (mkTimeseries {
      id = 8;
      title = "Datastore used";
      gridPos = half 12 18;
      expr = "max by (datastore) (pbs_used{${pbs}})";
      legendFormat = "{{datastore}}";
      unit = "bytes";
    })
  ];
}
