{
  lib,
  buildHomeAssistantComponent,
  fetchFromGitHub,
  bleak,
  paho-mqtt,
}:

buildHomeAssistantComponent rec {
  owner = "krahabb";
  domain = "meross_lan";
  version = "6.0.2";

  src = fetchFromGitHub {
    owner = "krahabb";
    repo = "meross_lan";
    rev = "v${version}";
    hash = "sha256-dlmaJOlVnkh8Hp2fjtyvqtk82gzkSuot+wsvaTAwEtI=";
  };

  dependencies = [
    bleak
    paho-mqtt
  ];

  meta = with lib; {
    description = "Meross LAN integration for Home Assistant";
    homepage = "https://github.com/krahabb/meross_lan";
    license = licenses.mit;
  };
}
