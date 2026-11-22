{
  lib,
  buildHomeAssistantComponent,
  fetchFromGitHub,
}:

buildHomeAssistantComponent rec {
  owner = "marq24";
  domain = "evcc_intg";
  version = "2026.11.2";

  src = fetchFromGitHub {
    owner = "marq24";
    repo = "ha-evcc";
    rev = version;
    hash = "sha256-v52VgQfnPeNvMoL3aIdmv2yP+6Y1OvBJRp9ZWr30Cw4=";
  };

  meta = with lib; {
    description = "Home Assistant integration for evcc - Solar Charging";
    homepage = "https://github.com/marq24/ha-evcc";
    license = licenses.asl20;
  };
}
