# --- flake-parts/modules/nixos/services/networking/resolved.nix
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
{ localFlake }:
{ config, lib, ... }:
let
  inherit (lib) mkIf mkMerge mkEnableOption;
  inherit (localFlake.lib.modules) mkOverrideAtModuleLevel;

  cfg = config.tensorfiles.services.networking.resolved;
  _ = mkOverrideAtModuleLevel;
in
{
  options.tensorfiles.services.networking.resolved = {
    enable = mkEnableOption ''
      Enables NixOS module that configures/handles systemd-resolved as a local
      caching stub resolver for workstations.

      Without it, NixOS's nsncd forwards every lookup to the network resolver
      uncached, so chatty clients (Steam downloads, git fan-outs) trip the
      Pi-hole per-client rate limit and lose DNS altogether. Upstream servers
      still come from DHCP/NetworkManager (or `networking.nameservers`); the
      module only adds the cache and keeps resolved from bypassing the
      configured resolver:

      - `FallbackDNS` empty: never fall back to public resolvers, so Pi-hole
        filtering and local names keep applying.
      - `MulticastDNS`/`LLMNR` off: Avahi (and WiVRn on top of it) owns
        `.local`.
      - `DNSSEC` off: the upstream (unbound) validates.
      - `ResolveUnicastSingleLabel` on: bare host names (`pupibundle`) keep
        going to the network resolver, as they did with nsncd.
    '';
  };

  config = mkIf cfg.enable (mkMerge [
    # |----------------------------------------------------------------------| #
    {
      services.resolved = {
        enable = _ true;
        settings.Resolve = {
          FallbackDNS = _ [ ];
          MulticastDNS = _ false;
          LLMNR = _ false;
          DNSSEC = _ false;
          ResolveUnicastSingleLabel = _ true;
        };
      };
    }
    # |----------------------------------------------------------------------| #
  ]);

  meta.maintainers = with localFlake.lib.maintainers; [ tsandrini ];
}
