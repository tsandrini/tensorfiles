# --- flake-parts/infra-vars/variables.nix
#
# Author:  tsandrini <t@tsandrini.sh>
# URL:     https://github.com/tsandrini/tensorfiles
# License: MIT
#
# 888                                                .d888 d8b 888
# 888                                               d88P"  Y8P 888
# 888                                               888        888
# 888888 .d88b.  88888b.  .d8888b   .d88b.  888d888 888888 888 888  .d88b.  .d8888b
# 888   d8P  Y8b 888 "88b 88K      d88""88b 888P"   888    888 888 d8P  Y8b 88K
# 888   88888888 888  888 "Y8888b. 888  888 888     888    888 888 88888888 "Y8888b.
# Y88b. Y8b.     888  888      X88 Y88..88P 888     888    888 888 Y8b.          X88
#  "Y888 "Y8888  888  888  88888P'  "Y88P"  888     888    888 888  "Y8888   88888P'
_: rec {
  # TODO: We could decouple this into multiple separate flakeModule options,
  #       but is that worth it? We can still do that in the future
  #       if we need to so its not a big deal.
  common = {
    contacts = {
      securityEmail = "security@tsandrini.sh";
      contactEmail = "t@tsandrini.sh";
      monitoringEmail = "monitoring@tsandrini.sh";
    };
    networking = {
      defaultSubnet = "10.10.0.0/24";
      intranetSubnet = "10.0.33.0/24";
      iotSubnet = "10.30.0.0/24";
      defaultGateway = "10.10.0.1";
      defaultFirewallSubnets = [
        common.networking.defaultSubnet
        common.networking.intranetSubnet
        "192.168.11.0/24" # Meteopress vila
        "192.168.21.0/24" # Meteopress vila
        "192.168.31.0/24" # Meteopress vila
      ];
      defaultNameservers = [
        "10.10.0.10"
        "8.8.8.8"
        "8.8.4.4"
        "1.1.1.1"
      ];
    };
    services = {
      openssh = {
        defaultPort = 2222;
      };
      monitoring = {
        # NOTE: runs Loki/Prometheus/Grafana, every Alloy pushes here
        host = "blehbundle";
      };
      prometheus = {
        defaultPort = 9090;
        exporters = {
          node = {
            defaultPort = 9100;
          };
          anubis = {
            portRangeStart = 26000;
          };
        };
      };
    };
  };
  hosts = {
    # ----------------------------------
    "storagebundle-1" =
      let
        address = "u677704.your-storagebox.de";
      in
      {
        inherit address;
        host = address;
        user = "u677704";
        port = 23;
        repositoryRoot = "restic";
        ssh = {
          port = 23;
          user = "u677704";
        };
      };
    # ----------------------------------
    "krupikbundle" = {
      # NOTE: static DHCP lease on the vila router (vilekula-nuc, dnsmasq
      # dhcp-static-leases.conf) for 48:21:0b:7b:de:0d
      address = "192.168.31.136";
      # peer on mikrobundle's wg-remote-access; ssh aliases and deploys use it
      wgAddress = "10.0.33.16";
    };
    # ----------------------------------
    "navibundle" = {
      address = "10.10.0.204";
      wgAddress = "10.10.0.204"; # NOTE: always on site
    };
    # ----------------------------------
    "flatbundle" = {
      address = "10.10.0.110";
      wgAddress = "10.0.33.11";
    };
    # ----------------------------------
    "jetbundle" = {
      address = null;
      wgAddress = "10.0.33.10";
    };
    # ----------------------------------
    # OpenWrt (TP-Link Archer C6 v3.20), not a NixOS host
    "tpbundle" = {
      # NOTE: static DHCP lease on mikrobundle for 60:a4:b7:00:d1:89
      address = "10.10.0.2";
      ssh = {
        port = 22;
        user = "root";
      };
    };
    # ----------------------------------
    "remotebundle" =
      let
        address = "localhost";
      in
      {
        inherit address;
        publicAddress = "37.205.15.242";
        wgAddress = "10.0.33.13";
        users = {
          root = { };
          tsandrini = { };
        };
        services = {
          mailserver = rec {
            primaryDomain = "tsandrini.sh";
            fqdn = "mail.${primaryDomain}";
            domains = [
              primaryDomain
              "tsandrini.cz"
              "tsandrini.eu"
              "tsandrini.tech"
            ];
            securityEmail = "security@${primaryDomain}";
            monitoringEmail = "monitoring@${primaryDomain}";
          };

          immich = {
            port = 2283;
          };
          grafana = {
            server = {
              http_port = 3001;
              http_addr = "0.0.0.0";
            };
          };
          influxdb2 = {
            server = {
              http_port = 8086;
              http_addr = "localhost";
            };
          };
          loki = {
            server = {
              http_port = 3200;
              http_addr = "0.0.0.0";
            };
          };
          prometheus = {
            server = {
              http_port = 9090;
              http_addr = "localhost";
            };
            exporters = {
              node.port = common.services.prometheus.exporters.node.defaultPort;
              postgres.port = 9187;
              nginx.port = 9113;
              loki.port = hosts."remotebundle".services.loki.server.http_port;
              nginxlog.port = 9117;
              postfix.port = 9154;
              rspamd.port = 11334;
              dovecot.port = 9166;
            };
          };
          postgresql = {
            port = 5432;
            instances = {
              # NOTE: The user and database names need to be uqual for
              #       ensureDBOwnership to work
              "grafana" = {
                database = "grafana";
                user = "grafana";
              };
              "forgejo" = {
                database = "forgejo";
                user = "forgejo";
              };
              "immich" = {
                database = "immich";
                user = "immich";
              };
              "firefly-iii" = {
                database = "firefly-iii";
                user = "firefly-iii";
              };
              "hass" = {
                database = "hass";
                user = "hass";
              };
            };
          };
          pgadmin = {
            port = 5050;
          };
          forgejo = {
            server = {
              http_port = 3000;
              http_addr = "localhost";
            };
          };
          nginx =
            let
              inherit (common.services.prometheus.exporters.anubis) portRangeStart;
              primaryDomain = "tsandrini.sh";
              intranetDomain = "home.${primaryDomain}";
            in
            {
              inherit primaryDomain intranetDomain;
              virtualHosts = {
                "immutable-insights" = {
                  domain = "${primaryDomain}";
                  anubisMetricsPort = portRangeStart + 0;
                };
                "pgadmin" = {
                  domain = "pgadmin.${primaryDomain}";
                  proxyEndpoint = "${address}:${toString hosts."remotebundle".services.pgadmin.port}";
                  anubisMetricsPort = portRangeStart + 1;
                };
                "grafana" = {
                  domain = "grafana.${primaryDomain}";
                  proxyEndpoint = "${hosts."remotebundle".address}:${
                    toString hosts."remotebundle".services.grafana.server.http_port
                  }";
                  anubisMetricsPort = portRangeStart + 2;
                };
                "forgejo" = {
                  domain = "git.${primaryDomain}";
                  proxyEndpoint = "${hosts."remotebundle".address}:${
                    toString hosts."remotebundle".services.forgejo.server.http_port
                  }";
                  anubisMetricsPort = portRangeStart + 3;
                };
                "prometheus" = {
                  domain = "prometheus.${primaryDomain}";
                  proxyEndpoint = "${hosts."remotebundle".address}:${
                    toString hosts."remotebundle".services.prometheus.server.http_port
                  }";
                };
                "immich" = {
                  domain = "pics.${primaryDomain}";
                  proxyEndpoint = "${hosts."remotebundle".address}:${
                    toString hosts."remotebundle".services.immich.port
                  }";
                };
                "roundcube" = {
                  domain = "webmail.${primaryDomain}";
                  proxyEndpoint = null;
                };
                "rspamd" = {
                  domain = "rspamd.${primaryDomain}";
                  proxyEndpoint = "unix:/run/rspamd/worker-controller.sock:/";
                };
                "emil" = {
                  domain = "emil.${primaryDomain}";
                };
                "intra-pihole" = {
                  domain = "pihole.${intranetDomain}";
                  proxyEndpoint = "${hosts."pupibundle".address}";
                };
                # --- mtpr ---
                "infra-docs-mtpr" = {
                  domain = "infra-docs-wip.mtpr.${primaryDomain}";
                  proxyEndpoint = null;
                };
              };
            };
        };
      };
    # ----------------------------------
    "blehbundle" =
      let
        address = "10.0.33.15";
        # NOTE: services proxy to themselves over loopback, `address` is the WG IP
        localAddress = "localhost";
      in
      {
        inherit address;
        publicAddress = "46.38.255.68";
        wgAddress = "10.0.33.15";
        users = {
          root = { };
          tsandrini = { };
        };
        services = {
          mailserver = rec {
            primaryDomain = "tsandrini.sh";
            fqdn = "mail.${primaryDomain}";
            domains = [
              primaryDomain
              "tsandrini.cz"
              "tsandrini.eu"
              "tsandrini.tech"
            ];
            securityEmail = "security@${primaryDomain}";
            monitoringEmail = "monitoring@${primaryDomain}";
          };

          immich = {
            port = 2283;
          };
          grafana = {
            server = {
              http_port = 3001;
              http_addr = "0.0.0.0";
            };
          };
          influxdb2 = {
            server = {
              http_port = 8086;
              http_addr = "localhost";
            };
          };
          loki = {
            server = {
              http_port = 3200;
              http_addr = "0.0.0.0";
            };
          };
          prometheus = {
            server = {
              http_port = 9090;
              http_addr = "localhost";
            };
            exporters = {
              node.port = common.services.prometheus.exporters.node.defaultPort;
              postgres.port = 9187;
              nginx.port = 9113;
              loki.port = hosts."blehbundle".services.loki.server.http_port;
              nginxlog.port = 9117;
              postfix.port = 9154;
              rspamd.port = 11334;
              dovecot.port = 9166;
            };
          };
          postgresql = {
            port = 5432;
            instances = {
              # NOTE: The user and database names need to be uqual for
              #       ensureDBOwnership to work
              "grafana" = {
                database = "grafana";
                user = "grafana";
              };
              "forgejo" = {
                database = "forgejo";
                user = "forgejo";
              };
              "immich" = {
                database = "immich";
                user = "immich";
              };
              "firefly-iii" = {
                database = "firefly-iii";
                user = "firefly-iii";
              };
              "hass" = {
                database = "hass";
                user = "hass";
              };
            };
          };
          pgadmin = {
            port = 5050;
          };
          forgejo = {
            server = {
              http_port = 3000;
              http_addr = "localhost";
            };
          };
          nginx =
            let
              inherit (common.services.prometheus.exporters.anubis) portRangeStart;
              primaryDomain = "tsandrini.sh";
              intranetDomain = "home.${primaryDomain}";
            in
            {
              inherit primaryDomain intranetDomain;
              virtualHosts = {
                "immutable-insights" = {
                  domain = "${primaryDomain}";
                  anubisMetricsPort = portRangeStart + 0;
                };
                "pgadmin" = {
                  domain = "pgadmin.${primaryDomain}";
                  proxyEndpoint = "${localAddress}:${toString hosts."blehbundle".services.pgadmin.port}";
                  anubisMetricsPort = portRangeStart + 1;
                };
                "grafana" = {
                  domain = "grafana.${primaryDomain}";
                  proxyEndpoint = "${localAddress}:${toString hosts."blehbundle".services.grafana.server.http_port}";
                  anubisMetricsPort = portRangeStart + 2;
                };
                "forgejo" = {
                  domain = "git.${primaryDomain}";
                  proxyEndpoint = "${localAddress}:${toString hosts."blehbundle".services.forgejo.server.http_port}";
                  anubisMetricsPort = portRangeStart + 3;
                };
                "prometheus" = {
                  domain = "prometheus.${primaryDomain}";
                  proxyEndpoint = "${localAddress}:${
                    toString hosts."blehbundle".services.prometheus.server.http_port
                  }";
                };
                "immich" = {
                  domain = "pics.${primaryDomain}";
                  proxyEndpoint = "${localAddress}:${toString hosts."blehbundle".services.immich.port}";
                };
                "roundcube" = {
                  domain = "webmail.${primaryDomain}";
                  proxyEndpoint = null;
                };
                "rspamd" = {
                  domain = "rspamd.${primaryDomain}";
                  proxyEndpoint = "unix:/run/rspamd/worker-controller.sock:/";
                };
                "emil" = {
                  domain = "emil.${primaryDomain}";
                };
                "intra-pihole" = {
                  domain = "pihole.${intranetDomain}";
                  proxyEndpoint = "${hosts."pupibundle".address}";
                };
                # --- mtpr ---
                "infra-docs-mtpr" = {
                  domain = "infra-docs-wip.mtpr.${primaryDomain}";
                  proxyEndpoint = null;
                };
              };
            };
        };
      };
    # ----------------------------------
    "pupibundle" =
      let
        address = "10.10.0.10";
      in
      {
        inherit address;
        users = {
          root = { };
          tsandrini = { };
        };
        services = {
          unbound = {
            port = 5335;
            iotPorts = {
              noInternet = 5336;
              internet = 5337;
            };
          };
          home-assistant = {
            # NOTE: nginx's upstream only; HA's own port lives in its storage
            port = 8123;
          };
          mosquitto.port = 1883;
          zigbee2mqtt.port = 8080; # the frontend
          ccdash-hub = {
            port = 7837;
            # workstations whose collectors report here (one token each)
            collectors = [
              "navibundle"
              "flatbundle"
              "krupikbundle"
            ];
          };
          nginx.virtualHosts = {
            "intra-ccdash" = {
              domain = "ccdash.${hosts."blehbundle".services.nginx.intranetDomain}";
              proxyEndpoint = "127.0.0.1:${toString hosts."pupibundle".services.ccdash-hub.port}";
            };
            "intra-ha" = {
              domain = "ha.${hosts."blehbundle".services.nginx.intranetDomain}";
              proxyEndpoint = "127.0.0.1:${toString hosts."pupibundle".services.home-assistant.port}";
            };
            "intra-z2m" = {
              domain = "z2m.${hosts."blehbundle".services.nginx.intranetDomain}";
              proxyEndpoint = "127.0.0.1:${toString hosts."pupibundle".services.zigbee2mqtt.port}";
            };
          };
          prometheus = {
            exporters = {
              node.port = common.services.prometheus.exporters.node.defaultPort;
              pihole.port = 9617;
              unbound.port = 9167;
            };
          };
        };
      };
    # ----------------------------------
  };
}
