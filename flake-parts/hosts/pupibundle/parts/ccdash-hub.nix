# --- flake-parts/hosts/pupibundle/parts/ccdash-hub.nix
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
#
# The ccdash hub (meta/plans/ccdash-hub/spec.md): every workstation's
# collector reports here over `wss://ccdash.home.tsandrini.sh/collect`; the
# web UI (installable as a PWA), the API and the Web Push notifications
# are served from here. Intranet only: nginx listens on the LAN
# address with the `*.home` wildcard cert and allows the home and WireGuard
# subnets. Each piece waits for its secret.
{
  inputs,
  secretsPath,
  infraVars,
}:
{
  config,
  lib,
  hostName,
  ...
}:
let
  inherit (builtins) pathExists;
  inherit (lib) mkIf mkMerge;

  selfVars = infraVars.hosts."${hostName}";
  hubVars = selfVars.services.ccdash-hub;
  nginxVars = infraVars.hosts."blehbundle".services.nginx;
  vhost = selfVars.services.nginx.virtualHosts."intra-ccdash";

  secret = name: "${secretsPath}/${name}.age";
  uiToken = "hosts/${hostName}/ccdash-ui-token";
  wedosEnv = "hosts/${hostName}/wedos-acme-env";
  collectorToken = host: "common/ccdash-collector-token-${host}";
  collectors = builtins.filter (host: pathExists (secret (collectorToken host))) hubVars.collectors;

  hubCheck = pathExists (secret uiToken);
  tlsCheck = pathExists (secret wedosEnv);
in
{
  imports = [ inputs.ccdash.nixosModules.hub ];

  config = mkMerge [
    # |----------------------------------------------------------------------| #
    {
      warnings =
        lib.optional (!hubCheck) "ccdash hub: ${uiToken}.age is missing, the hub stays off."
        ++ lib.optional (!tlsCheck) "ccdash hub: ${wedosEnv}.age is missing, no TLS vhost.";
    }
    # |----------------------------------------------------------------------| #
    (mkIf hubCheck {
      services.ccdash-hub = {
        enable = true;
        # NOTE: x86_64 derivations (cross-compiled hub, static panel), built by
        # the deploying machine (deploy-rs `remoteBuild = false`)
        package = inputs.ccdash.packages.x86_64-linux.ccdash-aarch64-linux;
        webPackage = inputs.ccdash.packages.x86_64-linux.ccdash-web;
        inherit (hubVars) port;
        tokenFile = config.age.secrets."${uiToken}".path;
        collectors = lib.genAttrs collectors (host: config.age.secrets."${collectorToken host}".path);
        nginx = {
          enable = tlsCheck;
          inherit (vhost) domain;
        };
        backup.enable = true;
        # NOTE: ~/ProjectBundle of the workstations as bare repositories under
        # sync.directory/workspace (restic covers it); git enters the closure here
        workspace.enable = true;
        # NOTE: the worktrees of sessions travel as units of their own, removal included
        worktrees.sync = true;
        settings = {
          host = hostName;
          # NOTE: no `store.retention_days`: the hub keeps its history for good,
          # a year of trends needs it (Settings › Deployment says what it costs)
          # NOTE: that sessions are told to work in worktrees (CLAUDE.md, "Git") is
          # set in the panel now: Settings › Knowledge
          workspaces.dirs = map (w: "/home/tsandrini/ProjectBundle/${w}") [
            "meteopress"
            "PesekMudra"
            "tsandrini"
          ];
          push.subject = "mailto:${infraVars.common.contacts.securityEmail}";
          # NOTE: vila VLAN 31 is no network of the hub's; mikrobundle routes this
          # one /32 (UDP/9 from here only) into the vila site tunnel, the vila
          # router keeps a permanent neighbour entry for the sleeping box
          wake.via.krupikbundle = infraVars.hosts."krupikbundle".address;
        };
      };

      # NOTE: the database's nightly copies, the collectors' Claude Code
      # state (sessions, prompt history; plain files outside the database),
      # the workspace repositories (sync.directory/workspace) and the
      # published reports (plain HTML files outside the database). Not the
      # files attached to prompts (attachments.directory): they are dropped
      # after 30 days anyway and the sessions keep what Claude read
      tensorfiles.services.backup.restic.paths = with config.services.ccdash-hub; [
        backup.directory
        sync.directory
        reports.directory
      ];

      age.secrets = {
        "${uiToken}" = {
          file = secret uiToken;
          owner = "ccdash";
        };
      }
      // lib.genAttrs (map collectorToken collectors) (name: {
        file = secret name;
        owner = "ccdash";
      });
    })
    # |----------------------------------------------------------------------| #
    (mkIf (hubCheck && tlsCheck) {
      # NOTE: port 80 belongs to pihole-FTL's web server; TLS only
      services.nginx.virtualHosts."${vhost.domain}" = {
        listen = [
          {
            addr = selfVars.address;
            port = 443;
            ssl = true;
          }
        ];
        onlySSL = true;
        useACMEHost = nginxVars.intranetDomain;
        extraConfig = ''
          allow ${infraVars.common.networking.defaultSubnet};
          allow ${infraVars.common.networking.intranetSubnet};
          deny all;
        '';
      };
    })
    # |----------------------------------------------------------------------| #
  ];
}
