# --- flake-parts/modules/nixos/system/oom-killer.nix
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
{ localFlake }:
{ config, lib, ... }:
let
  inherit (lib)
    mkIf
    mkMerge
    mkEnableOption
    mkOption
    optionals
    concatStringsSep
    types
    ;
  inherit (localFlake.lib.modules) mkOverrideAtModuleLevel;

  cfg = config.tensorfiles.system.oom-killer;
  _ = mkOverrideAtModuleLevel;

  # earlyoom matches POSIX EREs against /proc/<pid>/comm (15 chars at most)
  # NOTE: no backslashes, systemd's $EARLYOOM_ARGS splitting eats them
  anchoredAlternation = names: "^(${concatStringsSep "|" names})$";
  # `.<name>-wrapped` (NixOS wrapper) as `comm` truncates it to 15 chars
  wrapped = name: "[.]?${name}(-w[a-z]*)?";
in
{
  options.tensorfiles.system.oom-killer = {
    enable = mkEnableOption ''
      Enables NixOS module that keeps the machine reachable when memory runs
      out, instead of letting it thrash for hours:

      1. **Kernel backstop**: MGLRU thrashing protection
         (`/sys/kernel/mm/lru_gen/min_ttl_ms`). The kernel OOM killer runs as
         soon as the working set of the last N ms can no longer stay resident.
      2. **Early killer**: `earlyoom`, which kills single processes before the
         kernel has to, preferring the `prefer` list and sparing the `avoid`
         list.

      `systemd-oomd` is switched off. It kills whole cgroups, and on a niri +
      DMS desktop every app launched from the shell shares one scope with DMS
      itself, so its victim would be the whole desktop, or every background
      Claude session at once.
    '';

    thrashingProtectionMs = mkOption {
      type = types.nullOr types.ints.positive;
      default = 1000;
      example = 3000;
      description = ''
        Value written to `/sys/kernel/mm/lru_gen/min_ttl_ms`: the working set
        of the last N milliseconds is never evicted, and the kernel OOM killer
        runs when it cannot be kept. 1000 is the upstream recommendation for
        desktops; larger values hide more lag but kill earlier. `null` leaves
        the kernel default (0, no protection).

        See <https://docs.kernel.org/admin-guide/mm/multigen_lru.html>.
      '';
    };

    prefer = mkOption {
      type = types.listOf types.str;
      default = [
        (wrapped "firefox")
        "Isolated Web Co"
        "Web Content"
        "WebExtensions"
        "Privileged Cont"
        "RDD Process"
        "Utility Process"
      ];
      description = ''
        Process names (POSIX extended regexes, matched whole against the
        15-character `comm`) that earlyoom kills first: their `oom_score` gets
        +300. Defaults to Firefox (wrapped `.firefox-wrapped` included) and its
        content processes, the usual biggest and cheapest-to-restart memory
        user on a workstation.
      '';
    };

    avoid = mkOption {
      type = types.listOf types.str;
      default = [
        "niri"
        (wrapped "quickshell")
        "[.]?xwayland-sat[a-z]*"
        "Xwayland"
        (wrapped "sunshine")
        "sshd(-session)?"
        (wrapped "ghostty")
        (wrapped "claude")
      ];
      description = ''
        Process names (same format as `prefer`) that earlyoom kills last, with
        `oom_score` -300: the compositor and shell, remote access (Sunshine,
        sshd), the terminal and Claude Code sessions (a killed ghostty hangs up
        every Claude session inside it). These are lowered, not exempt; when they
        are all that is left, they go too.
      '';
    };

    notifications = mkOption {
      type = types.bool;
      default = false;
      description = ''
        Whether earlyoom sends a desktop notification for every process it
        kills (through `systembus-notify` in the user session).
      '';
    };
  };

  config = mkIf cfg.enable (mkMerge [
    # |----------------------------------------------------------------------| #
    {
      services.earlyoom = {
        enable = _ true;
        enableNotifications = _ cfg.notifications;
        extraArgs = _ (
          (optionals (cfg.prefer != [ ]) [
            "--prefer"
            (anchoredAlternation cfg.prefer)
          ])
          ++ (optionals (cfg.avoid != [ ]) [
            "--avoid"
            (anchoredAlternation cfg.avoid)
          ])
        );
      };

      # NOTE: NixOS runs it by default but monitors no cgroup unless the
      # enable*Slice options are set; one killer, see the enable description
      systemd.oomd.enable = _ false;
    }
    # |----------------------------------------------------------------------| #
    (mkIf (cfg.thrashingProtectionMs != null) {
      systemd.tmpfiles.settings."10-oom-killer" = {
        "/sys/kernel/mm/lru_gen/enabled".w.argument = _ "y";
        "/sys/kernel/mm/lru_gen/min_ttl_ms".w.argument = _ (toString cfg.thrashingProtectionMs);
      };
    })
    # |----------------------------------------------------------------------| #
  ]);

  meta.maintainers = with localFlake.lib.maintainers; [ tsandrini ];
}
