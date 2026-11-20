{
  config,
  ...
}:
{
  imports = [
    ../modules/monitoring
  ];

  mares.monitoring.alloy.extraScrapeTargets = [
    {
      job = "ntfy";
      targets = [ "localhost:${toString config.mares.notification.ntfy.metricsPort}" ];
    }
  ];
}
