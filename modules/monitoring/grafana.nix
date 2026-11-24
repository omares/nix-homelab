{
  lib,
  config,
  pkgs,
  ...
}:
let
  cfg = config.mares.monitoring.grafana;
  serverCfg = config.mares.monitoring.server;
  influxdbCfg = config.mares.monitoring.influxdb;

  dashLib = import ../../lib/grafana-dashboards.nix { inherit pkgs lib; };

  # grafana.com dashboards with a single DS_PROMETHEUS input
  promDashboard = uid: id: version: sha256: {
    inherit id version sha256;
    transform =
      dashboard:
      lib.pipe dashboard [
        (dashLib.setUid uid)
        (dashLib.replaceDatasources [
          {
            key = "DS_PROMETHEUS";
            value = "prometheus-main";
          }
        ])
      ];
  };

  # Applies f to every string in a dashboard (queries, variables, links)
  mapStrings =
    f: v:
    if builtins.isString v then
      f v
    else if builtins.isList v then
      map (mapStrings f) v
    else if builtins.isAttrs v then
      lib.mapAttrs (_: mapStrings f) v
    else
      v;

  # pgbouncer_exporter moved the stats counters to pgbouncer_stats_totals_*, the mixin still uses the old names
  pgbouncerTotals = mapStrings (
    builtins.replaceStrings [ "pgbouncer_stats_" ] [ "pgbouncer_stats_totals_" ]
  );

  # Pre-rendered monitoring mixin dashboards (https://monitoring-mixins.dev)
  mixinsRev = "f94a74bc7262db1e90e5c71e5bd675bece74c4a4";
  mixinDashboard =
    {
      mixin,
      file,
      sha256,
      uid ? null,
      fix ? lib.id,
    }:
    {
      url = "https://raw.githubusercontent.com/monitoring-mixins/website/${mixinsRev}/assets/${mixin}/dashboards/${file}";
      inherit sha256;
      transform =
        dashboard:
        lib.pipe dashboard [
          (d: if uid == null then d else dashLib.setUid uid d)
          (
            d:
            d
            // {
              # Pin datasource variables, and drop links to the *-logs dashboards we don't provision
              templating.list = map (
                v:
                if v.type == "datasource" && v.query == "prometheus" then
                  v
                  // {
                    current = {
                      text = "Prometheus";
                      value = "prometheus-main";
                    };
                  }
                else
                  v
              ) d.templating.list;
              links = builtins.filter (l: !(lib.hasInfix "logs" (l.url or ""))) (d.links or [ ]);
            }
          )
          fix
        ];
    };

  # Alloy ships its rendered mixin in its own repo
  alloyRev = "66ebea856dffb242f921775e9552a133f60dc5c1";
  alloyDashboard =
    file: uid: sha256:
    mixinDashboard {
      mixin = "alloy";
      inherit file uid sha256;
      # Queries use cluster=~"$cluster" and namespace=~"$namespace", labels we don't set
      fix =
        d:
        d
        // {
          templating.list = map (
            v:
            if
              lib.elem v.name [
                "cluster"
                "namespace"
              ]
            then
              {
                inherit (v) name;
                type = "constant";
                query = ".*";
                hide = 2;
              }
            else
              v
          ) d.templating.list;
        };
    }
    // {
      url = "https://raw.githubusercontent.com/grafana/alloy/${alloyRev}/operations/alloy-mixin/rendered/dashboards/${file}";
    };

  dashboardConfigs = {
    node-exporter-full = {
      id = 1860;
      version = 37;
      sha256 = "0qza4j8lywrj08bqbww52dgh2p2b9rkhq5p313g72i57lrlkacfl";
      transform =
        dashboard:
        let
          # Panels without data on Proxmox VMs or with upstream bugs:
          # Hardware Misc row, guest CPU, cpufreq, interrupts detail, process_* panels,
          # NIC speed (virtio reports -1), IP forwarding (irate on a gauge)
          dropIds = [
            304
            319
            321
            259
            308
            64
            149
            280
            81
          ];
          # node_network_up has no operstate label
          fixExpr =
            builtins.replaceStrings
              [ ''node_network_up{operstate="up",'' ]
              [ ''node_network_info{operstate="up",'' ];
          fixPanel =
            panel:
            panel
            // lib.optionalAttrs (panel ? targets) {
              targets = map (t: t // lib.optionalAttrs (t ? expr) { expr = fixExpr t.expr; }) panel.targets;
            }
            // lib.optionalAttrs (panel ? panels) { panels = cleanPanels panel.panels; };
          cleanPanels = panels: map fixPanel (builtins.filter (p: !(builtins.elem p.id dropIds)) panels);
        in
        lib.pipe dashboard [
          (dashLib.setUid "node-exporter-full")
          (d: d // { panels = cleanPanels d.panels; })
        ];
    };

    loki-logs = {
      id = 13639;
      version = 2;
      sha256 = "101lai075g45sspbnik2drdqinzmgv1yfq6888s520q8ia959m6r";
      transform =
        dashboard:
        lib.pipe dashboard [
          (dashLib.setUid "loki-logs")
          (dashLib.replaceDatasources [
            {
              key = "DS_LOKI";
              value = "loki-main";
            }
          ])
          # Replace variables: add host, rename app to service
          (
            d:
            d
            // {
              templating = d.templating // {
                list = [
                  # Host variable (new)
                  {
                    name = "host";
                    label = "Host";
                    type = "query";
                    datasource = {
                      type = "loki";
                      uid = "loki-main";
                    };
                    query = "label_values(host)";
                    refresh = 1;
                    includeAll = true;
                    allValue = ".+";
                    multi = true;
                    sort = 1;
                    current = {
                      text = "All";
                      value = "$__all";
                    };
                  }
                  # Service variable (renamed from app)
                  {
                    name = "service";
                    label = "Service";
                    type = "query";
                    datasource = {
                      type = "loki";
                      uid = "loki-main";
                    };
                    query = ''label_values({host=~"$host"}, job)'';
                    refresh = 1;
                    includeAll = true;
                    allValue = ".+";
                    multi = true;
                    sort = 1;
                    current = {
                      text = "All";
                      value = "$__all";
                    };
                  }
                  # Level variable (maps to syslog priority)
                  {
                    name = "level";
                    label = "Level";
                    type = "custom";
                    # Grafana custom variables use query string with "text : value" pairs
                    query = "All : .+,Critical : [0-2],Error : 3,Warning : 4,Notice : 5,Info : 6,Debug : 7";
                    options = [
                      {
                        text = "All";
                        value = ".+";
                        selected = true;
                      }
                      {
                        text = "Critical";
                        value = "[0-2]";
                        selected = false;
                      }
                      {
                        text = "Error";
                        value = "3";
                        selected = false;
                      }
                      {
                        text = "Warning";
                        value = "4";
                        selected = false;
                      }
                      {
                        text = "Notice";
                        value = "5";
                        selected = false;
                      }
                      {
                        text = "Info";
                        value = "6";
                        selected = false;
                      }
                      {
                        text = "Debug";
                        value = "7";
                        selected = false;
                      }
                    ];
                    current = {
                      text = "All";
                      value = ".+";
                      selected = true;
                    };
                    # Single-select so Grafana passes the regex values unescaped
                    includeAll = false;
                    multi = false;
                  }
                ]
                # Keep other variables that aren't 'app'
                ++ (builtins.filter (var: var.name != "app") d.templating.list);
              };
            }
          )
          (
            d:
            let
              datasource = {
                type = "loki";
                uid = "loki-main";
              };
              selector = ''{host=~"$host", job=~"$service", priority=~"$level"} |~ "(?i)$search"'';
              levels = [
                {
                  priority = "0";
                  name = "emergency";
                  color = "dark-red";
                }
                {
                  priority = "1";
                  name = "alert";
                  color = "dark-red";
                }
                {
                  priority = "2";
                  name = "critical";
                  color = "dark-red";
                }
                {
                  priority = "3";
                  name = "error";
                  color = "red";
                }
                {
                  priority = "4";
                  name = "warning";
                  color = "orange";
                }
                {
                  priority = "5";
                  name = "notice";
                  color = "yellow";
                }
                {
                  priority = "6";
                  name = "info";
                  color = "green";
                }
                {
                  priority = "7";
                  name = "debug";
                  color = "blue";
                }
              ];
            in
            d
            // {
              panels = [
                {
                  id = 6;
                  title = "Log volume by level";
                  type = "timeseries";
                  inherit datasource;
                  gridPos = {
                    h = 7;
                    w = 16;
                    x = 0;
                    y = 0;
                  };
                  targets = [
                    {
                      refId = "A";
                      inherit datasource;
                      expr = "sum by (priority) (count_over_time(${selector} [$__auto]))";
                      legendFormat = "{{priority}}";
                    }
                  ];
                  fieldConfig = {
                    defaults.custom = {
                      drawStyle = "bars";
                      fillOpacity = 80;
                      lineWidth = 0;
                      stacking.mode = "normal";
                    };
                    overrides = map (l: {
                      matcher = {
                        id = "byName";
                        options = l.priority;
                      };
                      properties = [
                        {
                          id = "displayName";
                          value = l.name;
                        }
                        {
                          id = "color";
                          value = {
                            mode = "fixed";
                            fixedColor = l.color;
                          };
                        }
                      ];
                    }) levels;
                  };
                  options = {
                    legend = {
                      displayMode = "list";
                      placement = "right";
                    };
                    tooltip.mode = "multi";
                  };
                }
                {
                  id = 7;
                  title = "Errors by host / service";
                  type = "bargauge";
                  inherit datasource;
                  gridPos = {
                    h = 7;
                    w = 8;
                    x = 16;
                    y = 0;
                  };
                  targets = [
                    {
                      refId = "A";
                      inherit datasource;
                      queryType = "instant";
                      expr = ''topk(10, sum by (host, job) (count_over_time({host=~"$host", job=~"$service", priority=~"[0-3]"} |~ "(?i)$search" [$__range])))'';
                      legendFormat = "{{host}} / {{job}}";
                    }
                  ];
                  fieldConfig.defaults = {
                    color.mode = "fixed";
                    color.fixedColor = "red";
                  };
                  options = {
                    orientation = "horizontal";
                    displayMode = "basic";
                    reduceOptions.calcs = [ "lastNotNull" ];
                  };
                }
                {
                  id = 2;
                  title = "Logs";
                  type = "logs";
                  inherit datasource;
                  gridPos = {
                    h = 24;
                    w = 24;
                    x = 0;
                    y = 7;
                  };
                  targets = [
                    {
                      refId = "A";
                      inherit datasource;
                      expr = "${selector} | logfmt | drop __error__, __error_details__";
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
          )
        ];
    };

    postgresql = {
      id = 9628;
      version = 7;
      sha256 = "0xmk68kqb9b8aspjj2f8wxv2mxiqk9k3xs0yal4szmzbv65c6k66";
      transform =
        dashboard:
        let
          # process_* panels show the exporters (and alloy) on db-01, not the Postgres server
          dropIds = [
            22
            24
            26
          ];
          # tup_* counters are row counts, not bytes; the graphs plot rates instead of raw counters
          rowStatIds = [
            10
            11
            12
          ];
          rowGraphIds = [
            5
            6
            7
            8
            14
          ];
          # PG17 removed these from pg_stat_bgwriter
          removedMetrics = [
            "pg_stat_bgwriter_buffers_backend{"
            "pg_stat_bgwriter_buffers_backend_fsync{"
            "pg_stat_bgwriter_buffers_checkpoint{"
          ];
          # Kubernetes release label, renamed bgwriter counters, checkpoint times moved to pg_stat_checkpointer
          fixExpr =
            builtins.replaceStrings
              [
                ''release="$release", ''
                "pg_stat_bgwriter_buffers_alloc{"
                "pg_stat_bgwriter_buffers_clean{"
                "pg_stat_bgwriter_checkpoint_write_time{"
                "pg_stat_bgwriter_checkpoint_sync_time{"
                "pg_settings_seq_page_cost"
              ]
              [
                ""
                "pg_stat_bgwriter_buffers_alloc_total{"
                "pg_stat_bgwriter_buffers_clean_total{"
                "pg_stat_checkpointer_write_time_total{"
                "pg_stat_checkpointer_sync_time_total{"
                ''pg_settings_seq_page_cost{instance="$instance"}''
              ];
          rate = expr: "rate(${lib.removeSuffix " != 0" expr}[$__rate_interval])";
          fixPanel =
            panel:
            let
              isRowGraph = builtins.elem panel.id rowGraphIds;
            in
            panel
            // lib.optionalAttrs (panel ? targets) {
              targets = map (t: t // { expr = (if isRowGraph then rate else lib.id) (fixExpr t.expr); }) (
                builtins.filter (t: !(lib.any (m: lib.hasInfix m t.expr) removedMetrics)) panel.targets
              );
            }
            // lib.optionalAttrs (builtins.elem panel.id rowStatIds) { format = "short"; }
            // lib.optionalAttrs isRowGraph {
              yaxes = lib.imap0 (i: axis: if i == 0 then axis // { format = "short"; } else axis) panel.yaxes;
            }
            // lib.optionalAttrs (panel.id == 34) { title = "General"; };
          instanceVar = {
            name = "instance";
            label = "Instance";
            type = "query";
            datasource = {
              type = "prometheus";
              uid = "prometheus-main";
            };
            query = "label_values(pg_up, instance)";
            refresh = 1;
          };
        in
        lib.pipe dashboard [
          (dashLib.setUid "postgresql")
          (dashLib.replaceDatasources [
            {
              key = "DS_PROMETHEUS";
              value = "prometheus-main";
            }
          ])
          (
            d:
            d
            // {
              tags = [
                "postgres"
                "prometheus"
              ];
              panels = map fixPanel (builtins.filter (p: !(builtins.elem p.id dropIds)) d.panels);
              templating.list = map (v: if v.name == "instance" then instanceVar else v) (
                builtins.filter (
                  v:
                  !(builtins.elem v.name [
                    "namespace"
                    "release"
                  ])
                ) d.templating.list
              );
            }
          )
        ];
    };

    nginx = {
      id = 12708;
      version = 1;
      sha256 = "0bgpwiw733y6vw4985srdj6a4w4pbjw0fdp6ggb2zyidpicyllag";
      transform =
        dashboard:
        lib.pipe dashboard [
          (dashLib.setUid "nginx")
          (dashLib.replaceDatasources [
            {
              key = "DS_PROMETHEUS";
              value = "prometheus-main";
            }
          ])
        ];
    };

    ssl-certificates = {
      # Dashboard for node-cert-exporter (SSL certificate expiry monitoring)
      # Dashboard 9999 is designed for Kubernetes, so we transform queries to work without K8s labels
      id = 9999;
      version = 1;
      sha256 = "0qfsj8zyc0nj8c4g2sx2xzw6rmvl1brlqg22n84qavyy72kjkjnv";
      transform =
        dashboard:
        lib.pipe dashboard [
          (dashLib.setUid "ssl-certificates")
          (dashLib.replaceDatasources [
            {
              key = "DS_PROMETHEUS";
              value = "prometheus-main";
            }
          ])
          # Replace the Kubernetes table-old panel; only leaf certs of live ACME dirs
          # (skips .minica, .lego, chain/issuer files and *.bck copies)
          (
            d:
            d
            // {
              tags = [ "node-cert-exporter" ];
              panels = [
                {
                  id = 2;
                  type = "table";
                  title = "Certificates";
                  datasource = {
                    type = "prometheus";
                    uid = "prometheus-main";
                  };
                  gridPos = {
                    h = 16;
                    w = 24;
                    x = 0;
                    y = 0;
                  };
                  targets = [
                    {
                      refId = "A";
                      expr = ''min by (instance, dns_names, path) (ssl_certificate_expiry_seconds{path=~"/var/lib/acme/[^/.][^/]*\\.mares\\.id/cert\\.pem"})'';
                      format = "table";
                      instant = true;
                    }
                  ];
                  transformations = [
                    {
                      id = "organize";
                      options = {
                        excludeByName.Time = true;
                        indexByName = {
                          dns_names = 0;
                          Value = 1;
                          instance = 2;
                          path = 3;
                        };
                        renameByName = {
                          dns_names = "Names";
                          Value = "Expires in";
                          instance = "Host";
                          path = "Path";
                        };
                      };
                    }
                  ];
                  fieldConfig = {
                    defaults.custom.align = "auto";
                    overrides = [
                      {
                        matcher = {
                          id = "byName";
                          options = "Expires in";
                        };
                        properties = [
                          {
                            id = "unit";
                            value = "dtdurations";
                          }
                          {
                            id = "custom.cellOptions";
                            value.type = "color-background";
                          }
                          {
                            id = "thresholds";
                            value = {
                              mode = "absolute";
                              steps = [
                                {
                                  color = "red";
                                  value = null;
                                }
                                {
                                  color = "orange";
                                  value = 1209600;
                                }
                                {
                                  color = "green";
                                  value = 2592000;
                                }
                              ];
                            };
                          }
                        ];
                      }
                    ];
                  };
                  options.sortBy = [
                    {
                      displayName = "Expires in";
                      desc = false;
                    }
                  ];
                }
              ];
            }
          )
        ];
    };

    exportarr.dashboard = import ./dashboards/media.nix { inherit lib; };

    monitoring.dashboard = import ./dashboards/monitoring.nix { inherit lib; };

    proxmox.dashboard = import ./dashboards/proxmox.nix { inherit lib; };

    uptime.dashboard = import ./dashboards/uptime.nix { inherit lib; };

    technitium.dashboard = import ./dashboards/technitium.nix { inherit lib; };

    pbs.dashboard = import ./dashboards/pbs.nix { inherit lib; };

    fleet.dashboard = import ./dashboards/fleet.nix { inherit lib; };

    backups.dashboard = import ./dashboards/backups.nix { inherit lib; };

    logs-overview.dashboard = import ./dashboards/logs-overview.nix { inherit lib; };

    proxy.dashboard = import ./dashboards/proxy.nix { inherit lib; };

    mosquitto =
      promDashboard "mosquitto" 17721 1
        "1mxyib9k35ipqhry976q2g7l3nxk0cbhv43xb27l2zr1c1hxnb4m";

    unifi-sites =
      promDashboard "unifi-sites" 11311 5
        "0pwz5fdp4ybfgjnydip6p6wy2siikcg0ikz9li65pmwwmawx49mb";
    unifi-usw =
      promDashboard "unifi-usw" 11312 9
        "1v82bzp5m6zvmvjcchd3704rsd0pg3190lvjpsy0zq883dzz94m1";
    unifi-usg =
      promDashboard "unifi-usg" 11313 9
        "0ldngl8rpqkcx6y5qna4w4pl9b91ksfrnxk4lmllj2wlihkvfzzb";
    unifi-uap =
      promDashboard "unifi-uap" 11314 10
        "1g1chjl1zm24l3an3jam0svrbq29k8166699c2467zy2kbgsq0nv";
    unifi-clients =
      promDashboard "unifi-clients" 11315 9
        "1rf60hb5daxha3fiz2j53yrw7hk6rmwg798siiykn8zkjqkmjgz9";

    prometheus-overview = mixinDashboard {
      mixin = "prometheus";
      file = "prometheus.json";
      sha256 = "171qbkbjy0g1rlzg0nl09h6bpy27d1cic8cxjpljnq7g0jnk5l4w";
      uid = "prometheus-overview";
      # "All" is `.+`, which needs a cluster label we don't set
      fix =
        d:
        d
        // {
          templating.list = map (
            v:
            if v.name == "cluster" then
              v
              // {
                allValue = ".*";
                hide = 2;
              }
            else
              v
          ) d.templating.list;
        };
    };

    grafana-overview = mixinDashboard {
      mixin = "grafana";
      file = "grafana-overview.json";
      sha256 = "1xmf7ymfc6jv6q94d1908wi5d02rmkcsg7sc4wnk5vlks7w886n9";
      uid = "grafana-overview";
    };

    influxdb-overview = mixinDashboard {
      mixin = "influxdb";
      file = "influxdb-instance-overview.json";
      sha256 = "0kzhf8i69sdlnaagwc2ylp18dnvnfbrkfh2jnjkjs9q1ajqhfr5y";
    };

    # Per-probe drilldown next to the uptime overview; uid kept for its self-links
    blackbox = mixinDashboard {
      mixin = "blackbox_exporter";
      file = "blackbox-exporter.json";
      sha256 = "09r2a2m6bp9v29avxwb1y1c2ai2z3fvcs6q7bsd62nyayzilsyai";
      # Selectors match the cluster label exactly and we don't set one
      fix =
        d:
        lib.pipe d [
          (mapStrings (
            builtins.replaceStrings
              [
                ''{cluster="$cluster"}''
                ''cluster="$cluster", ''
                ''cluster="$cluster",''
              ]
              [
                "{}"
                ""
                ""
              ]
          ))
          (d: d // { templating.list = builtins.filter (v: v.name != "cluster") d.templating.list; })
        ];
    };

    # uids kept, the two dashboards link to each other
    alloy-resources =
      alloyDashboard "alloy-resources.json" "alloy-resources"
        "1sbvpy7yk0kg178ri4iykqmjapj1fqxlm5zmmnw12i31jwi0dwcd";
    alloy-controller =
      alloyDashboard "alloy-controller.json" "alloy-controller"
        "1yjmrwk59nynz65sp91sp1c8608nkbzq85mb6s6cy2xbf48lvjh4";
    alloy-prometheus =
      alloyDashboard "alloy-prometheus-remote-write.json" "alloy-prometheus"
        "1v0n3870fqjamha2hqiwv11m5ksrc1g7vrz0brrw57icprq5r4ix";
    alloy-loki =
      alloyDashboard "alloy-loki.json" "alloy-loki"
        "0kxxrcqdjrqizzb3fipqnmsngdb0rcvwb6njq4sbba1j0cwi60gw";

    pgbouncer-overview = mixinDashboard {
      mixin = "pgbouncer";
      file = "pgbouncer-overview.json";
      sha256 = "0q43aw6azc5pzmbj249rzhigw3g2s2ljd7kk8qq3qa7f95dwwh3k";
      fix = pgbouncerTotals;
    };
    pgbouncer-cluster-overview = mixinDashboard {
      mixin = "pgbouncer";
      file = "pgbouncer-cluster-overview.json";
      sha256 = "0nrbwl4hynwqvn3sbgkx97ga6g3p024pchwdhl0pd5i87jjn1n1k";
      fix = pgbouncerTotals;
    };

  };

  dashboardFolders = {
    Hosts = [
      "fleet"
      "node-exporter-full"
      "proxmox"
      "uptime"
      "blackbox"
      "pbs"
      "backups"
      "loki-logs"
      "logs-overview"
    ];
    Network = [
      "proxy"
      "unifi-sites"
      "unifi-usw"
      "unifi-usg"
      "unifi-uap"
      "unifi-clients"
      "technitium"
      "nginx"
      "ssl-certificates"
    ];
    Databases = [
      "postgresql"
      "pgbouncer-overview"
      "pgbouncer-cluster-overview"
      "influxdb-overview"
    ];
    Apps = [
      "exportarr"
      "mosquitto"
    ];
    Monitoring = [
      "monitoring"
      "prometheus-overview"
      "grafana-overview"
      "alloy-resources"
      "alloy-controller"
      "alloy-prometheus"
      "alloy-loki"
    ];
  };

  # Unlisted dashboards land in General
  folderOf =
    name: lib.findFirst (f: lib.elem name dashboardFolders.${f}) "" (lib.attrNames dashboardFolders);

  mkDashboardProvider =
    name: dashCfg:
    let
      dashboardPath =
        if dashCfg ? dashboard then
          builtins.toFile "${name}.json" (builtins.toJSON dashCfg.dashboard)
        else if dashCfg ? id then
          dashLib.fetchDashboard {
            inherit name;
            inherit (dashCfg) id version sha256;
          }
        else
          dashLib.fetchDashboardFromUrl {
            inherit name;
            inherit (dashCfg) url sha256;
          };
    in
    dashLib.dashboardEntry {
      inherit name;
      path = dashboardPath;
      # Grafana skips unchanged files on provisioning, so a folder change alone would never move a
      # dashboard. Embedding the folder changes the file whenever the folder does.
      transform =
        dashboard: (dashCfg.transform or lib.id) dashboard // { provisionedFolder = folderOf name; };
    }
    // {
      folder = folderOf name;
    };

  dashboardProviders = lib.mapAttrsToList mkDashboardProvider dashboardConfigs;
in
{
  options.mares.monitoring.grafana = {
    enable = lib.mkEnableOption "Enable Grafana";

    domain = lib.mkOption {
      type = lib.types.str;
      default = "grafana.mares.id";
      description = "Domain for Grafana";
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 3000;
      description = "Port for Grafana";
    };

    adminPasswordFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = "Path to file containing admin password (for sops-nix integration)";
    };

    secretKeyFile = lib.mkOption {
      type = lib.types.path;
      description = "Path to file containing the key Grafana encrypts secrets in its database with (loaded via systemd LoadCredential).";
    };

    influxdbTokenFile = lib.mkOption {
      type = lib.types.path;
      description = "Path to file containing InfluxDB token (loaded via systemd LoadCredential).";
    };

    ntfy = {
      url = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        example = "https://ntfy.example.com/alerts";
        description = "ntfy topic URL all alerts are routed to; null keeps Grafana's default routing.";
      };

      tokenFile = lib.mkOption {
        type = lib.types.path;
        description = "Path to the ntfy access token file (loaded via systemd LoadCredential).";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    services.grafana = {
      enable = true;

      # Grafana 13 no longer bundles these datasources and would download them at startup
      declarativePlugins = with pkgs.grafanaPlugins; [
        prometheus
        loki
        influxdb
        grafana-lokiexplore-app
        grafana-metricsdrilldown-app
      ];

      settings = {
        server = {
          http_addr = "0.0.0.0";
          http_port = cfg.port;
          domain = cfg.domain;
          root_url = "https://${cfg.domain}";
        };

        security = {
          admin_user = "admin";
          admin_password =
            if cfg.adminPasswordFile != null then
              "$__file{/run/credentials/grafana.service/admin-password}"
            else
              "$__file{/var/lib/grafana/admin-password}";
          secret_key = "$__file{/run/credentials/grafana.service/secret-key}";
        };

        analytics.reporting_enabled = false;
        analytics.check_for_updates = false;
      };

      provision = {
        enable = true;

        datasources.settings.datasources = [
          {
            name = "Prometheus";
            type = "prometheus";
            uid = "prometheus-main";
            access = "proxy";
            url = "http://localhost:${toString serverCfg.prometheus.port}";
            isDefault = true;
          }
          {
            name = "Loki";
            type = "loki";
            uid = "loki-main";
            access = "proxy";
            url = "http://localhost:${toString serverCfg.loki.port}";
          }
          {
            name = "InfluxDB";
            type = "influxdb";
            uid = "influxdb-main";
            access = "proxy";
            url = "http://${influxdbCfg.bindAddress}:${toString serverCfg.influxdb.port}";
            jsonData = {
              version = "Flux";
              organization = "mares";
              defaultBucket = "home-assistant";
            };
            secureJsonData = {
              token = "$__file{/run/credentials/grafana.service/influxdb-token}";
            };
          }
        ];

        dashboards.settings.providers = dashboardProviders;

        alerting = lib.mkIf (cfg.ntfy.url != null) {
          contactPoints.settings = {
            apiVersion = 1;
            contactPoints = [
              {
                orgId = 1;
                name = "ntfy";
                receivers = [
                  {
                    uid = "ntfy";
                    type = "webhook";
                    settings = {
                      # ntfy's built-in grafana template turns the webhook payload into title and message
                      url = "${cfg.ntfy.url}?template=grafana";
                      authorization_scheme = "Bearer";
                      authorization_credentials = "$__file{/run/credentials/grafana.service/ntfy-token}";
                    };
                  }
                ];
              }
            ];
          };

          policies.settings = {
            apiVersion = 1;
            policies = [
              {
                orgId = 1;
                receiver = "ntfy";
                group_by = [
                  "grafana_folder"
                  "alertname"
                ];
                # A homelab, not an on-call rotation: bundle alerts and remind once a day at most
                group_wait = "1m";
                group_interval = "15m";
                repeat_interval = "24h";
              }
            ];
          };

          rules.settings = {
            apiVersion = 1;
            groups = import ./alert-rules.nix;
          };
        };
      };
    };

    systemd.services.grafana.serviceConfig.LoadCredential = [
      "influxdb-token:${cfg.influxdbTokenFile}"
      "secret-key:${cfg.secretKeyFile}"
    ]
    ++ lib.optional (cfg.adminPasswordFile != null) "admin-password:${cfg.adminPasswordFile}"
    ++ lib.optional (cfg.ntfy.url != null) "ntfy-token:${cfg.ntfy.tokenFile}";

    systemd.tmpfiles.rules = lib.optional (
      cfg.adminPasswordFile == null
    ) "f /var/lib/grafana/admin-password 0600 grafana grafana - admin";

    networking.firewall.allowedTCPPorts = [ cfg.port ];
  };
}
