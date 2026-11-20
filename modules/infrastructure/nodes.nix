{
  config,
  ...
}:
let
  cfg = config.mares.infrastructure;
in
{

  mares.infrastructure = {
    proxy = {
      domain = "mares.id";
    };
    nodes = {
      atuin-01 = {
        tags = [ "infra" ];
        roles = [
          config.flake.nixosModules.role-atuin-server
          config.flake.nixosModules.role-atuin-client
          config.flake.nixosModules.role-monitoring-client
        ];
        host = "10.10.22.247";

        dns = {
          vlan = "vm";
        };

        proxy = {
          port = 8888;
          subdomains = [ "atuin" ];
        };
      };

      build-01 = {
        tags = [ "build" ];
        roles = [
          config.flake.nixosModules.role-proxmox-builder
          config.flake.nixosModules.role-atuin-client
          config.flake.nixosModules.role-monitoring-client
        ];
        host = "10.10.22.122";

        dns = {
          vlan = "vm";
        };
      };

      dns-03 = {
        tags = [
          "dns"
          "infra"
          "technitium"
          "technitium-primary"
        ];
        roles = [
          config.flake.nixosModules.role-dns-technitium-primary
          config.flake.nixosModules.role-atuin-client
          config.flake.nixosModules.role-monitoring-client
          config.flake.nixosModules.role-monitoring-technitium
        ];
        host = "10.10.22.199";

        dns = {
          vlan = "vm";
        };

        proxy = {
          port = 5380;
          subdomains = [ "technitium" ];
        };
      };

      dns-04 = {
        tags = [
          "dns"
          "infra"
          "technitium"
          "technitium-secondary"
        ];
        roles = [
          config.flake.nixosModules.role-dns-technitium-secondary
          config.flake.nixosModules.role-atuin-client
          config.flake.nixosModules.role-monitoring-client
          config.flake.nixosModules.role-monitoring-technitium
        ];
        host = "10.10.22.225";

        dns = {
          vlan = "vm";
        };
      };

      mon-01 = {
        tags = [ "infra" ];
        roles = [
          config.flake.nixosModules.role-monitoring-server
          config.flake.nixosModules.role-monitoring-pve
          config.flake.nixosModules.role-monitoring-pbs
          config.flake.nixosModules.role-monitoring-unifi
          config.flake.nixosModules.role-monitoring-client
          config.flake.nixosModules.role-atuin-client
        ];

        dns = {
          vlan = "vm";
        };

        host = "10.10.22.241";

        proxy = {
          port = 3000;
          subdomains = [ "grafana" ];
          websockets = true;
        };
      };

      proxy-01 = {
        tags = [ "infra" ];
        roles = [
          config.flake.nixosModules.role-proxy
          config.flake.nixosModules.role-proxmox-legacy
          config.flake.nixosModules.role-atuin-client
          config.flake.nixosModules.role-monitoring-client
          config.flake.nixosModules.role-monitoring-nginx
        ];
        host = "10.10.22.103";
      };

      db-01 = {
        tags = [ "infra" ];
        roles = [
          config.flake.nixosModules.role-postgres
          config.flake.nixosModules.role-postgres-backup
          config.flake.nixosModules.role-atuin-client
          config.flake.nixosModules.role-monitoring-client
          config.flake.nixosModules.role-monitoring-postgres
        ];

        dns = {
          vlan = "vm";
        };

        host = "10.10.22.102";
      };

      starr-sabnzbd-01 = {
        tags = [ "starr" ];
        roles = [
          config.flake.nixosModules.role-starr-sabnzbd
          config.flake.nixosModules.role-proxmox-legacy
          config.flake.nixosModules.role-atuin-client
          config.flake.nixosModules.role-monitoring-client
          config.flake.nixosModules.role-monitoring-starr-sabnzbd
        ];
        host = "10.10.22.233";

        dns = {
          vlan = "vm";
        };

        proxy = {
          port = 8080;
          subdomains = [ "sabnzbd" ];
          websockets = true;
        };
      };

      starr-prowlarr-01 = {
        tags = [ "starr" ];
        roles = [
          config.flake.nixosModules.role-starr-prowlarr
          config.flake.nixosModules.role-proxmox-legacy
          config.flake.nixosModules.role-atuin-client
          config.flake.nixosModules.role-monitoring-client
          config.flake.nixosModules.role-monitoring-starr-prowlarr
        ];
        host = "10.10.22.147";

        proxy = {
          port = 9696;
          subdomains = [ "prowlarr" ];
          websockets = true;
        };
      };

      starr-radarr-01 = {
        tags = [ "starr" ];
        roles = [
          config.flake.nixosModules.role-starr-radarr
          config.flake.nixosModules.role-proxmox-legacy
          config.flake.nixosModules.role-atuin-client
          config.flake.nixosModules.role-monitoring-client
          config.flake.nixosModules.role-monitoring-starr-radarr
        ];
        host = "10.10.22.172";

        dns = {
          vlan = "vm";
        };

        proxy = {
          port = 7878;
          subdomains = [ "radarr" ];
          websockets = true;
        };
      };

      starr-sonarr-01 = {
        tags = [ "starr" ];
        roles = [
          config.flake.nixosModules.role-starr-sonarr
          config.flake.nixosModules.role-proxmox-legacy
          config.flake.nixosModules.role-atuin-client
          config.flake.nixosModules.role-monitoring-client
          config.flake.nixosModules.role-monitoring-starr-sonarr
        ];
        host = "10.10.22.235";

        dns = {
          vlan = "vm";
        };

        proxy = {
          port = 8989;
          subdomains = [ "sonarr" ];
          websockets = true;
        };
      };

      starr-recyclarr-01 = {
        tags = [ "starr" ];
        roles = [
          config.flake.nixosModules.role-starr-recyclarr
          config.flake.nixosModules.role-proxmox-legacy
          config.flake.nixosModules.role-atuin-client
          config.flake.nixosModules.role-monitoring-client
        ];

        host = "10.10.22.115";

        dns = {
          vlan = "vm";
        };
      };

      starr-jellyfin-01 = {
        tags = [ "starr" ];
        roles = [
          config.flake.nixosModules.role-starr-jellyfin
          config.flake.nixosModules.role-monitoring-starr-jellyfin
          config.flake.nixosModules.role-proxmox-legacy
          config.flake.nixosModules.role-atuin-client
          config.flake.nixosModules.role-monitoring-client
        ];
        host = "10.10.22.211";

        dns = {
          vlan = "vm";
        };

        proxy = {
          port = 8096;
          subdomains = [ "jellyfin" ];
          websockets = true;
          denyLocations = [ "/metrics" ];
        };
      };

      starr-jellyseerr-01 = {
        tags = [ "starr" ];
        roles = [
          config.flake.nixosModules.role-starr-seerr
          config.flake.nixosModules.role-proxmox-legacy
          config.flake.nixosModules.role-atuin-client
          config.flake.nixosModules.role-monitoring-client
        ];

        host = "10.10.22.141";

        dns = {
          vlan = "vm";
        };

        proxy = {
          port = 5055;
          subdomains = [ "jellyseerr" ];
          websockets = true;
        };
      };

      nvr-server-01 = {
        tags = [ "nvr" ];
        roles = [
          config.flake.nixosModules.role-scrypted-server
          config.flake.nixosModules.role-atuin-client
          config.flake.nixosModules.role-monitoring-client
        ];

        host = "192.168.30.229";

        dns = {
          vlan = "vm";
        };

        proxy = {
          port = 38655;
          protocol = "https";
          subdomains = [ "scrypted" ];
          websockets = true;
        };
      };

      nvr-client-01 = {
        offline = true;
        tags = [ "nvr" ];
        roles = [
          config.flake.nixosModules.role-scrypted-client-openvino
          config.flake.nixosModules.role-atuin-client
          config.flake.nixosModules.role-monitoring-client
        ];

        host = "192.168.30.181";

        dns = {
          vlan = "vm";
        };
      };

      nvr-client-02 = {
        offline = true;
        tags = [ "nvr" ];
        roles = [
          config.flake.nixosModules.role-scrypted-client-openvino
          config.flake.nixosModules.role-atuin-client
          config.flake.nixosModules.role-monitoring-client
        ];

        host = "192.168.30.136";

        dns = {
          vlan = "vm";
        };
      };

      mqtt-01 = {
        tags = [ "automation" ];
        roles = [
          config.flake.nixosModules.role-mqtt
          config.flake.nixosModules.role-atuin-client
          config.flake.nixosModules.role-monitoring-client
          config.flake.nixosModules.role-monitoring-mosquitto
        ];

        host = "10.10.22.227";

        dns = {
          vlan = "vm";
        };
      };

      hass-01 = {
        tags = [ "automation" ];
        roles = [
          config.flake.nixosModules.role-hass
          config.flake.nixosModules.role-atuin-client
          config.flake.nixosModules.role-monitoring-client
        ];

        host = "10.10.22.104";

        dns = {
          vlan = "vm";
        };

        proxy = {
          port = 8123;
          subdomains = [ "ha" ];
          websockets = true;
        };
      };

      local-roborock-01 = {
        tags = [ "automation" ];
        roles = [
          config.flake.nixosModules.role-roborock-local-server
          config.flake.nixosModules.role-atuin-client
          config.flake.nixosModules.role-monitoring-client
        ];

        host = "10.10.22.125";

        dns = {
          vlan = "vm";
        };

        proxy = {
          port = 555;
          subdomains = [ "api-lrr" ];
          tlsStreams = [
            {
              listenPort = 8883;
              port = 8881;
            }
          ];
        };
      };

      z2m-01 = {
        tags = [ "automation" ];
        roles = [
          config.flake.nixosModules.role-z2m
          config.flake.nixosModules.role-atuin-client
          config.flake.nixosModules.role-monitoring-client
        ];

        host = "10.10.22.244";

        dns = {
          vlan = "vm";
        };

        proxy = {
          port = 8080;
          subdomains = [ "z2m" ];
          websockets = true;
        };
      };

      evcc-01 = {
        tags = [ "automation" ];
        roles = [
          config.flake.nixosModules.role-evcc
          config.flake.nixosModules.role-monitoring-client
          config.flake.nixosModules.role-atuin-client
        ];

        host = "10.10.22.197";

        dns = {
          vlan = "vm";
        };

        proxy = {
          port = 7070;
          subdomains = [ "evcc" ];
          websockets = true;
        };
      };

      wmbus-01 = {
        tags = [ "automation" ];
        roles = [
          config.flake.nixosModules.role-wmbusmeters
          config.flake.nixosModules.role-monitoring-client
          config.flake.nixosModules.role-atuin-client
        ];

        host = "10.10.22.171";

        dns = {
          vlan = "vm";
        };
      };

      gv2mqtt-01 = {
        tags = [ "automation" ];
        roles = [
          config.flake.nixosModules.role-govee2mqtt
          config.flake.nixosModules.role-monitoring-client
          config.flake.nixosModules.role-atuin-client
        ];

        host = "10.10.22.134";

        dns = {
          vlan = "vm";
        };

        proxy = {
          port = 8056;
          subdomains = [ "govee" ];
        };
      };

      ntfy-01 = {
        tags = [ "infra" ];
        roles = [
          config.flake.nixosModules.role-ntfy
          config.flake.nixosModules.role-monitoring-ntfy
          config.flake.nixosModules.role-monitoring-client
          config.flake.nixosModules.role-atuin-client
        ];

        host = "10.10.22.198";

        dns = {
          vlan = "vm";
        };

        proxy = {
          port = 2586;
          subdomains = [ "ntfy" ];
          websockets = true;
          # Subscriptions are long-lived streams, attachments can exceed nginx's 1M body default
          extraConfig = ''
            proxy_buffering off;
            proxy_request_buffering off;
            proxy_read_timeout 3m;
            proxy_send_timeout 3m;
            client_max_body_size 0;
          '';
        };
      };

      unifi = {
        managed = false;

        host = "192.168.1.1";

        dns = {
          vlan = "default";
        };

        proxy = {
          port = 443;
          protocol = "https";
          subdomains = [ "udm" ];
          websockets = true;
        };
      };

      truenas = {
        managed = false;

        host = "10.10.22.10";

        dns = {
          vlan = "vm";
        };

        proxy = {
          port = 80;
          websockets = true;
        };
      };

      nas-02 = {
        managed = false;

        host = "10.10.22.191";

        dns = {
          vlan = "vm";
        };

        proxy = {
          port = 80;
          subdomains = [ "truenas-backup" ];
          websockets = true;
        };
      };

      pve-01 = {
        managed = false;

        host = "192.168.20.21";

        dns = {
          vlan = "iot";
        };

        proxy = {
          port = 8006;
          subdomains = [ "pve" ];
          protocol = "https";
          websockets = true;
        };
      };

      pve-02 = {
        managed = false;

        host = "192.168.20.93";

        dns = {
          vlan = "iot";
        };

        proxy = {
          port = 8006;
          protocol = "https";
          websockets = true;
        };
      };

      pve-03 = {
        managed = false;

        host = "192.168.20.209";

        dns = {
          vlan = "iot";
        };
      };

      pbs-01 = {
        managed = false;

        host = "10.10.22.40";

        dns = {
          vlan = "vm";
        };

        proxy = {
          port = 8007;
          subdomains = [ "pbs" ];
          protocol = "https";
          websockets = true;
        };
      };

      vpn-01 = {
        tags = [
          "infra"
          "tailscale"
          "vpn"
        ];
        roles = [
          config.flake.nixosModules.role-tailscale-subnet-router
          config.flake.nixosModules.role-atuin-client
          config.flake.nixosModules.role-monitoring-client
        ];
        host = "192.168.20.228"; # Primary IP on IoT/PVE network

        dns = {
          vlan = "iot"; # Matches primary interface network (192.168.20.x)
        };
      };
    };
  };

}
