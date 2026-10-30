{ lib }:
let
  inherit (import ./lib.nix { inherit lib; })
    datasource
    targets
    steps
    mkStat
    mkTable
    ;

  node = ''job="node"'';

  byName = name: properties: {
    matcher = {
      id = "byName";
      options = name;
    };
    inherit properties;
  };

  percentColumn =
    name:
    byName name [
      {
        id = "unit";
        value = "percentunit";
      }
      {
        id = "decimals";
        value = 0;
      }
      {
        id = "custom.cellOptions";
        value.type = "color-text";
      }
      {
        id = "thresholds";
        value = steps [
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
      }
    ];

  durationColumn =
    name:
    byName name [
      {
        id = "unit";
        value = "dtdurations";
      }
      {
        id = "decimals";
        value = 0;
      }
    ];

  yesNo = yesColor: [
    {
      type = "value";
      options = {
        "0" = {
          text = "no";
          color = "green";
        };
        "1" = {
          text = "yes";
          color = yesColor;
        };
      };
    }
  ];
in
{
  uid = "fleet";
  title = "Fleet";
  tags = [
    "nixos"
    "prometheus"
  ];
  editable = false;
  refresh = "1m";
  schemaVersion = 39;
  time = {
    from = "now-24h";
    to = "now";
  };

  panels = [
    (mkStat {
      id = 1;
      title = "Hosts reporting";
      x = 0;
      w = 6;
      expr = "count(up{${node}} == 1)";
      thresholds = [
        [
          "blue"
          null
        ]
      ];
    })
    (mkStat {
      id = 2;
      title = "Hosts down";
      x = 6;
      w = 6;
      expr = "count(up{${node}} == 0) or vector(0)";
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
    (mkStat {
      id = 3;
      title = "Reboot pending";
      x = 12;
      w = 6;
      expr = "count(nixos_reboot_required{${node}} == 1) or vector(0)";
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
      id = 4;
      title = "Failed units";
      x = 18;
      w = 6;
      expr = "count(node_systemd_unit_state{${node}, state=\"failed\"} == 1) or vector(0)";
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
      id = 5;
      title = "Hosts";
      type = "table";
      inherit datasource;
      gridPos = {
        h = 18;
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
            { expr = "max by (instance) (up{${node}})"; }
            { expr = "max by (instance, build_id) (node_os_info{${node}})"; }
            { expr = "max by (instance, release) (node_uname_info{${node}})"; }
            { expr = "time() - max by (instance) (node_boot_time_seconds{${node}})"; }
            { expr = "time() - max by (instance) (nixos_activation_timestamp_seconds{${node}})"; }
            { expr = "max by (instance) (nixos_reboot_required{${node}})"; }
            { expr = "sum by (instance) (node_systemd_unit_state{${node}, state=\"failed\"})"; }
            {
              expr = "1 - avg by (instance) (rate(node_cpu_seconds_total{${node}, mode=\"idle\"}[5m]))";
            }
            {
              expr = "1 - max by (instance) (node_memory_MemAvailable_bytes{${node}} / node_memory_MemTotal_bytes{${node}})";
            }
            {
              expr = "1 - max by (instance) (node_filesystem_avail_bytes{${node}, mountpoint=\"/\"} / node_filesystem_size_bytes{${node}, mountpoint=\"/\"})";
            }
          ];
      transformations = [
        {
          id = "merge";
          options = { };
        }
        {
          id = "organize";
          options = {
            excludeByName = {
              Time = true;
              "Value #B" = true;
              "Value #C" = true;
            };
            indexByName = {
              instance = 0;
              "Value #A" = 1;
              build_id = 2;
              release = 3;
              "Value #D" = 4;
              "Value #E" = 5;
              "Value #F" = 6;
              "Value #G" = 7;
              "Value #H" = 8;
              "Value #I" = 9;
              "Value #J" = 10;
            };
            renameByName = {
              instance = "Host";
              "Value #A" = "Status";
              build_id = "NixOS";
              release = "Kernel";
              "Value #D" = "Uptime";
              "Value #E" = "Last deploy";
              "Value #F" = "Reboot pending";
              "Value #G" = "Failed units";
              "Value #H" = "CPU";
              "Value #I" = "Memory";
              "Value #J" = "Root disk";
            };
          };
        }
      ];
      fieldConfig = {
        defaults = { };
        overrides = [
          (byName "Status" [
            {
              id = "mappings";
              value = [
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
            }
            {
              id = "custom.cellOptions";
              value.type = "color-background";
            }
          ])
          (durationColumn "Uptime")
          (durationColumn "Last deploy")
          (byName "Reboot pending" [
            {
              id = "mappings";
              value = yesNo "orange";
            }
            {
              id = "custom.cellOptions";
              value.type = "color-text";
            }
          ])
          (byName "Failed units" [
            {
              id = "custom.cellOptions";
              value.type = "color-text";
            }
            {
              id = "thresholds";
              value = steps [
                [
                  "green"
                  null
                ]
                [
                  "red"
                  1
                ]
              ];
            }
          ])
          (percentColumn "CPU")
          (percentColumn "Memory")
          (percentColumn "Root disk")
        ];
      };
      options.sortBy = [
        {
          displayName = "Host";
          desc = false;
        }
      ];
    }

    (mkTable {
      id = 6;
      title = "Failed units";
      gridPos = {
        h = 8;
        w = 24;
        x = 0;
        y = 22;
      };
      expr = "max by (instance, name) (node_systemd_unit_state{${node}, state=\"failed\"} == 1)";
      exclude = [
        "Time"
        "Value"
      ];
      sortBy = "instance";
    })
  ];
}
