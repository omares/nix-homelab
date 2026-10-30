{
  lib,
  buildGo127Module,
  fetchFromGitHub,
}:
buildGo127Module rec {
  pname = "pbs-exporter";
  version = "0.9.4";

  src = fetchFromGitHub {
    owner = "natrontech";
    repo = "pbs-exporter";
    tag = "v${version}";
    hash = "sha256-eYFZaNPrPbZoKX4aoXhK3M0WmjkrASTt7qZZtCKuygs=";
  };

  vendorHash = "sha256-xqAkjKZxYnM8css9hJplMDSQ4G27a8tiw9aUV3SOJ4Y=";

  ldflags = [
    "-s"
    "-w"
    "-X main.Version=v${version}"
  ];

  meta = {
    description = "Prometheus exporter for Proxmox Backup Server";
    homepage = "https://github.com/natrontech/pbs-exporter";
    license = lib.licenses.gpl3Only;
    mainProgram = "pbs-exporter";
  };
}
