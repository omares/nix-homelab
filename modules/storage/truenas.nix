{
  config,
  mares,
  lib,
  ...
}:

let
  mountOptions = [
    "vers=4"
    "rw"
    "noatime"
    "_netdev"
  ];
in
{
  options.mares.storage.truenas = {

    media = {
      enable = lib.mkEnableOption "Mount the 'media' TrueNAS storage.";

      mountPoint = lib.mkOption {
        type = lib.types.path;
        default = "/mnt/media";
        description = "Local mount point where the remote media storage will be mounted";
        example = "/mnt/media";
      };
    };

    scrypted-large = {
      enable = lib.mkEnableOption "Mount the scrypted large storage";

      mountPoint = lib.mkOption {
        type = lib.types.path;
        default = "/mnt/scrypted-large";
        description = "Local mount point where the large storage will be mounted";
        example = "/mnt/scrypted-large";
      };
    };
  };

  config =
    let
      cfgMedia = config.mares.storage.truenas.media;
      cfgScrytedLarge = config.mares.storage.truenas.scrypted-large;
    in
    lib.mkMerge [
      (lib.mkIf cfgMedia.enable {
        fileSystems."${cfgMedia.mountPoint}" = {
          device = "${mares.infrastructure.nodes.truenas.dns.fqdn}:/mnt/storage01/Media";
          fsType = "nfs";
          options = mountOptions;
        };

        services.rpcbind.enable = lib.mkDefault true;
      })

      (lib.mkIf cfgScrytedLarge.enable {
        fileSystems."${cfgScrytedLarge.mountPoint}" = {
          device = "${mares.infrastructure.nodes.truenas.dns.fqdn}:/mnt/storage01/scrypted";
          fsType = "nfs";
          options = mountOptions;
        };

        services.rpcbind.enable = lib.mkDefault true;
      })
    ];
}
