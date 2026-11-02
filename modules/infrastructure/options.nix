{
  lib,
  config,
  ...
}:
let
  cfg = config.mares.infrastructure;

  mkDnsSubmodule =
    nodeName: domain:
    { config, ... }:
    {
      options = {
        vlan = lib.mkOption {
          type = lib.types.enum [
            "default"
            "iot"
            "not"
            "guest"
            "trusted"
            "vm"
          ];
          default = "vm";
          description = "On which VLAN the machine resides, used for the subdomain of the DNS entry.";
        };

        fqdn = lib.mkOption {
          type = lib.types.str;
          description = "Fully qualified DNS domain name for this node";
          default = "${nodeName}.${config.vlan}.${domain}";
          readOnly = true;
        };
      };
    };

  mkProxySubmodule =
    nodeName: domain:
    { config, ... }:
    {

      options = {
        port = lib.mkOption {
          type = lib.types.port;
          description = "Target port";
        };

        subdomains = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "Additional subdomains for this service";
        };

        protocol = lib.mkOption {
          type = lib.types.enum [
            "http"
            "https"
          ];
          default = "http";
          description = "Protocol to use in proxy address";
        };

        websockets = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "Whether to support proxying websocket connections with HTTP/1.1.";
        };

        ssl = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Enable SSL for this service";
        };

        denyLocations = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "Paths that are blocked on the proxy (deny all).";
          example = ''[ "/metrics" ]'';
        };

        extraConfig = lib.mkOption {
          type = lib.types.lines;
          default = "";
          description = "Additional nginx configuration for this virtual host";
        };

        tlsStreams = lib.mkOption {
          type = lib.types.listOf (
            lib.types.submodule {
              options = {
                listenPort = lib.mkOption {
                  type = lib.types.port;
                  description = "Port the proxy listens on with TLS.";
                };
                port = lib.mkOption {
                  type = lib.types.port;
                  description = "Target port receiving plain TCP.";
                };
              };
            }
          );
          default = [ ];
          description = "Raw TCP services (e.g. MQTT) the proxy terminates TLS for, using this vhost's certificate.";
          example = "[ { listenPort = 8883; port = 8881; } ]";
        };

        fqdn = lib.mkOption {
          type = lib.types.str;
          description = "Fully qualified domain name for this proxy";
          default = "${nodeName}.${domain}";
          readOnly = true;
        };

        url = lib.mkOption {
          type = lib.types.str;
          description = "Full URL for this proxy including protocol";
          default = "https://${config.fqdn}";
          readOnly = true;
        };
      };
    };
in
{
  options.mares.infrastructure = {
    lib = lib.mkOption {
      type = lib.types.attrs;
      default = import ../../lib {
        inherit lib;
      };
      description = "Custom library functions.";
    };

    proxy = {
      domain = lib.mkOption {
        type = lib.types.str;
        description = "Base domain for all services";
      };
    };

    nodes = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule (
          { name, ... }:
          {
            options = {
              managed = lib.mkOption {
                type = lib.types.bool;
                default = true;
                description = "Whether this node is managed by the deployment tool";
              };

              offline = lib.mkOption {
                type = lib.types.bool;
                default = false;
                description = "Whether this node has no internet access, so deployments copy everything over SSH instead of substituting from the binary cache";
              };

              system = lib.mkOption {
                type = lib.types.enum [
                  "x86_64-linux"
                  "aarch64-linux"
                ];
                default = "x86_64-linux";
                description = "Nodes system architecture";
              };

              roles = lib.mkOption {
                type = lib.types.listOf (
                  lib.types.attrs
                  // {
                    check =
                      val: lib.isFunction val || lib.isAttrs val && (val ? imports || val ? config || val ? options);
                    description = "valid NixOS module";
                  }
                );
                default = [ ];
                description = "List of roles to apply to the node. Must be NixOS module references";
                example = ''
                  [
                    config.flake.nixosModules.role-dns-technitium-primary
                    config.flake.nixosModules.role-builder
                  ]
                '';
              };

              host = lib.mkOption {
                type = lib.types.str;
                description = "IP address of the node";
              };

              user = lib.mkOption {
                type = lib.types.str;
                default = "omares";
                description = "User to deploy as";
              };

              dns = lib.mkOption {
                type = lib.types.nullOr (lib.types.submodule (mkDnsSubmodule name cfg.proxy.domain));
                default = null;
                description = "DNS configuration for this node";
              };

              proxy = lib.mkOption {
                type = lib.types.nullOr (lib.types.submodule (mkProxySubmodule name cfg.proxy.domain));
                default = null;
                description = "Proxy configuration for this node";
              };

              tags = lib.mkOption {
                type = lib.types.listOf lib.types.str;
                default = [ ];
                description = "Tags for this node (used for deployment groups and feature filtering)";
                example = ''[ "infra" "dns" "technitium" ]'';
              };
            };
          }
        )
      );
      default = { };
    };

  };
}
