{ lib }:
let
  inherit (import ./lib.nix { inherit lib; })
    loki
    mkLokiTimeseries
    mkLokiTable
    ;

  # Journal priorities: 0-3 emerg..err, 4 warning
  errors = ''{host=~"$host", priority=~"[0-3]"}'';
  systemd = ''{host=~"$host", syslog_identifier="systemd"}'';

in
{
  uid = "logs-overview";
  title = "Logs / Overview";
  tags = [
    "loki"
    "logs"
  ];
  editable = false;
  refresh = "1m";
  schemaVersion = 39;
  time = {
    from = "now-24h";
    to = "now";
  };

  links = [
    {
      title = "Logs / App";
      type = "link";
      url = "/d/loki-logs/logs-app";
      icon = "dashboard";
    }
  ];

  templating.list = [
    {
      name = "host";
      label = "Host";
      type = "query";
      datasource = loki;
      query = {
        type = 1;
        label = "host";
        refId = "host";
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
    (mkLokiTimeseries {
      id = 1;
      title = "Errors per host";
      gridPos = {
        h = 8;
        w = 12;
        x = 0;
        y = 0;
      };
      bars = true;
      stack = true;
      queries = [
        {
          expr = "sum by (host) (count_over_time(${errors} [$__auto]))";
          legendFormat = "{{host}}";
        }
      ];
    })
    (mkLokiTimeseries {
      id = 2;
      title = "Warnings per host";
      gridPos = {
        h = 8;
        w = 12;
        x = 12;
        y = 0;
      };
      bars = true;
      stack = true;
      queries = [
        {
          expr = ''sum by (host) (count_over_time({host=~"$host", priority="4"} [$__auto]))'';
          legendFormat = "{{host}}";
        }
      ];
    })

    (mkLokiTable {
      id = 3;
      title = "Top services by errors";
      gridPos = {
        h = 10;
        w = 12;
        x = 0;
        y = 8;
      };
      expr = "topk(20, sum by (host, job) (count_over_time(${errors} [$__range])))";
      columns = {
        host = "Host";
        job = "Service";
      };
      linkField = "Service";
    })
    (mkLokiTable {
      id = 4;
      title = "Top error messages";
      gridPos = {
        h = 10;
        w = 12;
        x = 12;
        y = 8;
      };
      # Digits are masked so messages that differ only in IDs, PIDs or times group together
      expr = ''topk(20, sum by (job, message) (count_over_time(${errors} | regexp `^(?P<message>.{0,120})` | label_format message=`{{ regexReplaceAll "[0-9]+" .message "N" }}` [$__range])))'';
      columns = {
        job = "Service";
        message = "Message";
      };
    })

    (mkLokiTable {
      id = 5;
      title = "Unit failures";
      gridPos = {
        h = 8;
        w = 12;
        x = 0;
        y = 18;
      };
      expr = ''sum by (host, failed_unit) (count_over_time(${systemd} |= "Failed with result" | regexp `^(?P<failed_unit>\S+): Failed with result` [$__range]))'';
      columns = {
        host = "Host";
        failed_unit = "Unit";
      };
    })
    (mkLokiTable {
      id = 6;
      title = "Restart loops";
      gridPos = {
        h = 8;
        w = 12;
        x = 12;
        y = 18;
      };
      expr = ''sum by (host, restarted_unit) (count_over_time(${systemd} |= "Scheduled restart job" | regexp `^(?P<restarted_unit>\S+): Scheduled restart job` [$__range]))'';
      columns = {
        host = "Host";
        restarted_unit = "Unit";
      };
    })
  ];
}
