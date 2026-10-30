{ lib }:
let
  inherit (import ./lib.nix { inherit lib; })
    loki
    mkLokiTimeseries
    mkLokiTable
    ;

  access = ''{host="proxy-01", syslog_identifier="nginx_access"} | json | vhost=~"$vhost"'';
  countBy =
    labels: filter: range:
    "sum by (${labels}) (count_over_time(${access} ${filter} [${range}]))";
in
{
  uid = "proxy";
  title = "Proxy";
  tags = [
    "loki"
    "nginx"
  ];
  editable = false;
  refresh = "1m";
  schemaVersion = 39;
  time = {
    from = "now-24h";
    to = "now";
  };

  templating.list = [
    {
      name = "vhost";
      label = "Site (regex)";
      type = "textbox";
      query = ".+";
      current = {
        text = ".+";
        value = ".+";
      };
    }
  ];

  panels = [
    (mkLokiTimeseries {
      id = 1;
      title = "Requests per site";
      gridPos = {
        h = 8;
        w = 12;
        x = 0;
        y = 0;
      };
      stack = true;
      queries = [
        {
          expr = countBy "vhost" "" "$__auto";
          legendFormat = "{{vhost}}";
        }
      ];
    })
    (mkLokiTimeseries {
      id = 2;
      title = "Status codes";
      gridPos = {
        h = 8;
        w = 12;
        x = 12;
        y = 0;
      };
      bars = true;
      stack = true;
      queries =
        map
          (c: {
            expr = "sum(${
              countBy "vhost" "| status >= ${toString (c * 100)} | status < ${toString ((c + 1) * 100)}" "$__auto"
            })";
            legendFormat = "${toString c}xx";
          })
          [
            2
            3
            4
            5
          ];
    })

    (mkLokiTimeseries {
      id = 3;
      title = "Response time p95 per site";
      gridPos = {
        h = 8;
        w = 12;
        x = 0;
        y = 8;
      };
      unit = "s";
      calcs = [
        "mean"
        "max"
      ];
      queries = [
        {
          expr = "quantile_over_time(0.95, ${access} | unwrap request_time [$__auto]) by (vhost)";
          legendFormat = "{{vhost}}";
        }
      ];
    })
    (mkLokiTable {
      id = 4;
      title = "Errors per site";
      gridPos = {
        h = 8;
        w = 12;
        x = 12;
        y = 8;
      };
      expr = countBy "vhost, status" "| status >= 400" "$__range";
      columns = {
        vhost = "Site";
        status = "Status";
      };
    })

    (mkLokiTable {
      id = 5;
      title = "Top failing paths";
      gridPos = {
        h = 10;
        w = 12;
        x = 0;
        y = 16;
      };
      expr = "topk(20, ${countBy "vhost, status, uri" "| status >= 400" "$__range"})";
      columns = {
        vhost = "Site";
        status = "Status";
        uri = "Path";
      };
    })
    (mkLokiTable {
      id = 6;
      title = "Top clients";
      gridPos = {
        h = 10;
        w = 12;
        x = 12;
        y = 16;
      };
      expr = "topk(20, ${countBy "client" "" "$__range"})";
      columns.client = "Client";
    })

    {
      id = 7;
      title = "Server errors (5xx)";
      type = "logs";
      datasource = loki;
      gridPos = {
        h = 10;
        w = 24;
        x = 0;
        y = 26;
      };
      targets = [
        {
          refId = "A";
          datasource = loki;
          expr = "${access} | status >= 500";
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
