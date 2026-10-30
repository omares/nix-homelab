{
  lib,
  config,
  pkgs,
  ...
}:
let
  cfg = config.mares.monitoring.alloy;
  file = "${cfg.textfileDirectory}/nixos.prom";

  # Parts a live switch can't replace, the host keeps running the booted ones until a reboot
  components = {
    kernel = "kernel";
    initrd = "initrd";
    kernel_modules = "kernel-modules";
    systemd = "systemd";
    dbus = "etc/systemd/system/dbus-broker.service";
  };

  # $1 is the system being activated: /run/current-system only points to it once activation is done
  writeStatus = pkgs.writeShellScript "nixos-status" ''
    set -eu
    current=$1
    # At boot, activation runs before /run/booted-system exists, and both are the same system
    booted=/run/booted-system
    [ -e "$booted" ] || booted=$current
    out=$(${pkgs.coreutils}/bin/mktemp ${file}.XXXXXX)
    pending=0
    {
      echo "# HELP nixos_reboot_required_component Whether the booted and the current system differ in this component."
      echo "# TYPE nixos_reboot_required_component gauge"
      ${lib.concatStringsSep "\n      " (
        lib.mapAttrsToList (name: path: ''
          if [ "$(${pkgs.coreutils}/bin/readlink -f "$booted/${path}")" != "$(${pkgs.coreutils}/bin/readlink -f "$current/${path}")" ]; then
            echo 'nixos_reboot_required_component{component="${name}"} 1'; pending=1
          else
            echo 'nixos_reboot_required_component{component="${name}"} 0'
          fi'') components
      )}
      echo "# HELP nixos_reboot_required Whether the host runs parts of an older system than the current one."
      echo "# TYPE nixos_reboot_required gauge"
      echo "nixos_reboot_required $pending"
      echo "# HELP nixos_activation_timestamp_seconds When the current system was last activated."
      echo "# TYPE nixos_activation_timestamp_seconds gauge"
      echo "nixos_activation_timestamp_seconds $(${pkgs.coreutils}/bin/date +%s)"
    } > "$out"
    ${pkgs.coreutils}/bin/chmod 0644 "$out"
    ${pkgs.coreutils}/bin/mv "$out" ${file}
  '';
in
{
  config = lib.mkIf cfg.enable {
    # Runs on every switch and on boot
    system.activationScripts.nixos-status = {
      deps = [ "specialfs" ];
      text = ''
        ${pkgs.coreutils}/bin/mkdir -p ${cfg.textfileDirectory}
        ${writeStatus} "$systemConfig"
      '';
    };
  };
}
