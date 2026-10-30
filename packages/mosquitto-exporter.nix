{
  lib,
  buildGoModule,
  fetchFromGitHub,
}:
buildGoModule {
  pname = "mosquitto-exporter";
  version = "0.8.0-unstable-2022-05-09";

  src = fetchFromGitHub {
    owner = "sapcc";
    repo = "mosquitto-exporter";
    rev = "e097dec2cf003f606caf92fafab1167a7da98375";
    hash = "sha256-ncs/E8qlyrjVrANWKf/P5yhIgYy6T5LRQxswJegTMsc=";
  };

  vendorHash = "sha256-fdUGkbS0io/xHbv0HLs8hzOT25RCP+dnC8MwT3sowGo=";

  meta = {
    description = "Prometheus exporter for Mosquitto broker metrics from $SYS topics";
    homepage = "https://github.com/sapcc/mosquitto-exporter";
    license = lib.licenses.asl20;
    mainProgram = "mosquitto-exporter";
  };
}
