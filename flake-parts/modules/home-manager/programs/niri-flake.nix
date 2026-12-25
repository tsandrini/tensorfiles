# --- flake-parts/modules/home-manager/programs/niri-flake.nix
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
{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib)
    mkIf
    mkMerge
    mkEnableOption
    mkOption
    literalExpression
    types
    ;
  inherit (localFlake.lib.modules) mkOverrideAtHmModuleLevel;

  cfg = config.tensorfiles.hm.programs.niri-flake;
  _ = mkOverrideAtHmModuleLevel;

  screenshot = pkgs.writeShellScriptBin "screenshot" ''
    set -euo pipefail
    export PATH=${
      lib.makeBinPath [
        pkgs.grim
        pkgs.slurp
        pkgs.satty
        pkgs.jq
        pkgs.wl-clipboard
        cfg.package
        pkgs.coreutils
      ]
    }:$PATH

    mode="region"
    delay="0"
    while [ $# -gt 0 ]; do
      case "$1" in
        --delay)
          delay="$2"
          shift 2
          ;;
        region | full | output)
          mode="$1"
          shift
          ;;
        *)
          echo "usage: screenshot [--delay SECONDS] region|full|output" >&2
          exit 2
          ;;
      esac
    done

    out_dir="''${XDG_PICTURES_DIR:-$HOME/Pictures}/Screenshots"
    mkdir -p "$out_dir"
    out_file="$out_dir/satty-$(date +%Y%m%d-%H%M%S).png"

    # NOTE: delay lets launchers (DMS spotlight, rofi, ...) fully dismiss
    # before grim/slurp paint over the screen.
    [ "$delay" = "0" ] || sleep "$delay"

    capture() {
      case "$1" in
        region)
          geom="$(slurp)" || exit 0
          [ -n "$geom" ] || exit 0
          grim -g "$geom" -
          ;;
        full)
          grim -
          ;;
        output)
          grim -o "$(niri msg --json focused-output | jq -r '.name')" -
          ;;
      esac
    }

    capture "$mode" | satty \
      --filename - \
      --output-filename "$out_file" \
      --early-exit \
      --copy-command wl-copy \
      --actions-on-enter save-to-clipboard
  '';

  toggleEdp = pkgs.writeShellScriptBin "toggle-edp" ''
    set -euo pipefail

    EDP="eDP-1"

    # Extract the block for eDP-1 (from its "Output ..." header until the next "Output ..." or EOF)
    block="$(
      niri msg outputs \
        | awk -v edp="(''${EDP})" '
            $0 ~ "^Output " {
              in_block = ($0 ~ edp)
            }
            in_block { print }
          '
    )"

    if [ -z "$block" ]; then
      exit 0
    fi

    if echo "$block" | grep -q "^[[:space:]]*Disabled[[:space:]]*$"; then
      niri msg output "$EDP" on
    else
      niri msg output "$EDP" off
    fi
  '';

  # --- HDR toggle: an include rendered at runtime that shadows the fallback
  # output block (niri takes the first `output "X"` it sees). Its geometry is
  # copied from DMS's block for the output, so a toggle reload changes nothing
  # but the `hdr` node.
  hdrOutputFile = "${config.xdg.stateHome}/niri/hdr-output.kdl";
  hdrOnMarker = "${config.xdg.stateHome}/niri/hdr-on";
  hdrNames = [ cfg.hdr.output ] ++ lib.optional (cfg.hdr.connector != null) cfg.hdr.connector;

  hdrHead = ''output "${cfg.hdr.output}" {'';
  hdrTail = mode: ''
    ${cfg.hdr.extraOutputConfig}
      hdr${lib.optionalString (mode == "on") " mode=\"on\""} {
        reference-luminance ${toString cfg.hdr.referenceLuminance}
      }
    }
  '';
  hdrTailFile = mode: pkgs.writeText "niri-hdr-${mode}-tail.kdl" (hdrTail mode);
  hdrOutputBlock = mode: ''
    ${hdrHead}
    ${cfg.hdr.outputConfig}
    ${hdrTail mode}
  '';
  # NOTE: only ever included at runtime, so the hm.kdl validation never sees
  # it -- validate it on its own
  hdrOnFile =
    pkgs.runCommand "niri-hdr-on.kdl"
      {
        nativeBuildInputs = [ cfg.package ];
        src = pkgs.writeText "niri-hdr-on.kdl" (hdrOutputBlock "on");
      }
      ''
        niri validate -c $src
        cp $src $out
      '';

  niriHdrToggle = pkgs.writeShellApplication {
    name = "niri-hdr-toggle";
    runtimeInputs = [
      cfg.package
      pkgs.coreutils
      pkgs.diffutils
      pkgs.gawk
      pkgs.libnotify
      pkgs.util-linux
    ];
    text = ''
      out=${lib.escapeShellArg hdrOutputFile}
      marker=${lib.escapeShellArg hdrOnMarker}
      dms=${lib.escapeShellArg (toString cfg.hdr.dmsOutputsFile)}
      names=${lib.escapeShellArg (lib.concatStringsSep "\n" hdrNames)}

      notify() {
        [ -n "''${NIRI_HDR_QUIET:-}" ] && return 0
        notify-send -a niri -h string:x-canonical-private-synchronous:niri-hdr "HDR: $1" "$2"
      }

      dms_body() {
        [ -n "$dms" ] && [ -r "$dms" ] || return 1
        awk -v names="$names" '
          BEGIN {
            n = split(names, list, "\n")
            for (i = 1; i <= n; i++) want["output \"" list[i] "\" {"] = 1
          }
          !depth {
            line = $0
            gsub(/^[ \t]+|[ \t]+$/, "", line)
            if (line in want) { depth = 1; found = 1 }
            next
          }
          {
            t = $0
            depth += gsub(/\{/, "", t) - gsub(/\}/, "", t)
            if (depth <= 0) exit
            print
          }
          END { exit !found }
        ' "$dms"
      }

      render() {
        local tail fallback body tmp err
        if [ "$1" = on ]; then
          tail=${hdrTailFile "on"}
          fallback=${hdrOnFile}
        else
          tail=${hdrTailFile "auto"}
          fallback=
        fi

        if body="$(dms_body)"; then
          tmp="$(mktemp "$out.XXXXXX")"
          printf '%s\n%s\n' ${lib.escapeShellArg hdrHead} "$body" > "$tmp"
          cat "$tail" >> "$tmp"
          if ! err="$(niri validate -c "$tmp" 2>&1)"; then
            rm -f "$tmp"
            printf '%s\n' "$err" >&2
            notify-send -u critical -a niri "HDR: output block rejected" \
              "kept the previous one; run 'niri-hdr-toggle sync' for the error"
            return 1
          fi
        elif [ -n "$fallback" ]; then
          tmp="$(mktemp "$out.XXXXXX")"
          cat "$fallback" > "$tmp"
        else
          rm -f "$out"
          return 0
        fi

        # NOTE: swapped in atomically -- niri polls the include every 500 ms
        if cmp -s "$tmp" "$out"; then rm -f "$tmp"; else mv -T "$tmp" "$out"; fi
      }

      cmd="''${1:-toggle}"
      case "$cmd" in
        on | off | toggle | sync | status) ;;
        *)
          echo "usage: niri-hdr-toggle [on|off|toggle|sync|status]" >&2
          exit 2
          ;;
      esac

      mkdir -p "$(dirname "$out")"
      exec 9>"$out.lock"
      flock 9

      current=auto
      [ -e "$marker" ] && current=on
      case "$cmd" in
        status)
          echo "$current"
          exit 0
          ;;
        on) target=on ;;
        off) target=auto ;;
        toggle) if [ "$current" = on ]; then target=auto; else target=on; fi ;;
        sync) target=$current ;;
      esac

      render "$target"
      if [ "$target" = on ]; then touch "$marker"; else rm -f "$marker"; fi

      [ "$cmd" = sync ] && exit 0
      if [ "$target" = on ]; then
        notify on "output stays in BT.2020 + PQ; launch HDR games now"
      else
        notify auto "SDR desktop; HDR only for fullscreen HDR clients"
      fi
    '';
  };

  extraKdl = pkgs.writeText "niri-extra.kdl" (
    lib.optionalString cfg.hdr.enable ''
      // `niri-hdr-toggle` renders the active block here; first-wins over the
      // fallback below and over dms/outputs.kdl
      include optional=true "${hdrOutputFile}"
      ${hdrOutputBlock "auto"}
    ''
    + cfg.extraConfig
  );
  hasExtraKdl = cfg.hdr.enable || cfg.extraConfig != "";
in
{
  options.tensorfiles.hm.programs.niri-flake = {
    enable = mkEnableOption ''
      TODO
    '';

    package = mkOption {
      type = types.package;
      default = pkgs.niri-unstable;
      defaultText = literalExpression "pkgs.niri-unstable";
      description = ''
        The niri package to run. The generated config is validated against it
        at build time, so a fork with extra config nodes (e.g. `niri-spicy`)
        has to be set here, not only on the NixOS side.
      '';
    };

    extraConfig = mkOption {
      type = types.lines;
      default = "";
      example = ''
        output "DP-1" {
          mode "3840x2160@240.000"
          hdr { reference-luminance 203; }
        }
      '';
      description = ''
        Raw KDL pulled in through an `include` placed *before* the modelled
        settings and before any DMS-generated files. Meant for nodes niri-flake
        does not model yet (e.g. `hdr` on `niri-spicy`). Validated with
        `package` at build time.

        NOTE: niri does not merge repeated `output "X"` blocks -- the first one
        wins wholesale, so an output declared here must carry its full config
        (mode, position, ...) and is no longer managed by DMS's display settings.
      '';
    };

    hdr = {
      enable = mkEnableOption ''
        an HDR-capable output declared in Nix (niri-spicy `hdr` node) plus a
        `niri-hdr-toggle` script and keybind switching it between `auto`
        (SDR desktop, HDR only for fullscreen HDR clients) and `on` (always
        BT.2020 + PQ, needed by games that probe HDR once at startup). The
        state resets to `auto` at login.
      '';

      output = mkOption {
        type = types.str;
        example = "Philips Consumer Electronics Company 32M2N8900P AU02611004077";
        description = ''
          Output name as niri matches it -- connector or the full
          `"Make Model Serial"` from `niri msg outputs`.
        '';
      };

      connector = mkOption {
        type = types.nullOr types.str;
        default = null;
        example = "DP-1";
        description = ''
          Connector of the output. Also matched when looking the output up in
          `dmsOutputsFile`, as DMS names its blocks by connector unless its
          display-name mode is set to the model.
        '';
      };

      outputConfig = mkOption {
        type = types.lines;
        example = ''
          mode "3840x2160@240.001"
          position x=0 y=0
        '';
        description = ''
          Body of the fallback `output` block, minus `extraOutputConfig` and
          the `hdr` node, used while `dmsOutputsFile` is unset or has no block
          for this output. Must be complete (mode, position, ...): niri takes
          the first `output "X"` block it sees.
        '';
      };

      extraOutputConfig = mkOption {
        type = types.lines;
        default = "";
        example = "max-bpc 10";
        description = ''
          Nodes appended to the output block on top of its geometry
          (`outputConfig` or the block from `dmsOutputsFile`), for settings
          DMS cannot express. Must not repeat a node DMS writes (mode, scale,
          position, transform, variable-refresh-rate, focus-at-startup, ...):
          niri rejects duplicates, and the toggle then keeps the previous
          block and sends a critical notification.
        '';
      };

      dmsOutputsFile = mkOption {
        type = types.nullOr types.str;
        default = null;
        example = literalExpression ''"''${config.xdg.configHome}/niri/dms/outputs.kdl"'';
        description = ''
          DMS-generated `outputs.kdl` the output's geometry is copied from, so
          DMS's display settings (mode, scale, position, rotation, VRR, ...)
          stay authoritative and toggling HDR keeps them. The block is
          re-rendered on every toggle, at login, and whenever DMS saves the
          file. `null` always uses `outputConfig`.
        '';
      };

      referenceLuminance = mkOption {
        type = types.int;
        default = 203;
        description = "SDR white in cd/m² while the output is in HDR mode.";
      };

      bind = mkOption {
        type = types.str;
        default = "Mod+Shift+D";
        description = "Keybind running `niri-hdr-toggle`.";
      };
    };

    workspaces = {
      output = mkOption {
        type = types.nullOr types.str;
        default = null;
        example = "DP-1";
        description = ''
          Output the pre-created named workspaces (1-8) are pinned to via
          `open-on-output`, so that the numeric `Mod+N` binds (which address
          workspaces by index on the focused output) work on the main monitor
          from the first boot. Accepts a connector name or the
          `"Make Model Serial"` string, same as niri `output` sections; falls
          back to the primary output when not connected. `null` leaves niri's
          default, i.e. the first output enumerated at startup.
        '';
      };
    };

    vrr = {
      appIds = mkOption {
        type = types.listOf types.str;
        default = [ "^steam_app_" ];
        example = [
          "^steam_app_"
          "^gamescope$"
        ];
        description = ''
          App-id regexes of windows that switch VRR on while they are visible,
          via a window rule with `variable-refresh-rate true`. Only affects
          outputs set to `variable-refresh-rate on-demand=true` (e.g. by DMS's
          display settings): `on-demand` alone never enables VRR, niri waits
          for a matching window. The default covers Proton games, which Proton
          names `steam_app_<appid>`. `[ ]` emits no rule.
        '';
      };
    };

    binds = {
      mod = mkOption {
        type = types.str;
        default = "Mod";
        description = "Default modkey to be used";
      };

      dms = {
        enable = mkEnableOption "Enables various default DMS keybinds";
      };

      screenshot = {
        enable = mkEnableOption "Enables grim + slurp + satty as the screenshot stack for niri";
      };
    };
  };

  imports = [
    # TODO: This is problematic, we would ideally import `inputs.niri.homeModules.niri`
    # however, `inputs.dms.homeModules.niri` also includes this module and that needs
    # to be imported as well, importing both leads to conflict so this leads us
    # with only a single option to import only `inputs.dms.homeModules.niri`, but
    # we logically can't do that here => we import nothing 💀💀💀

    # inputs.niri.homeModules.niri
  ];

  config = mkIf cfg.enable (mkMerge [
    # |----------------------------------------------------------------------| #
    {
      home.packages = [ toggleEdp ];

      programs.niri = {
        package = _ cfg.package;
        settings = {
          prefer-no-csd = _ true;
          # NOTE: empty = windows pick their width; unset, niri opens them at 50 %
          layout.default-column-width = _ { };
          # NOTE: an absolute store path so the include is also seen by the
          # build-time `niri validate`, not only at runtime
          includes = _ (lib.optional hasExtraKdl "${extraKdl}");
          workspaces = lib.listToAttrs (
            lib.genList (
              i:
              lib.nameValuePair (lib.fixedWidthNumber 2 (i + 1)) {
                name = _ (toString (i + 1));
                open-on-output = _ cfg.workspaces.output;
              }
            ) 8
          );

          input = {
            keyboard = {
              xkb = {
                layout = _ "us,cz";
                variant = _ ",qwerty";
                options = _ "grp:alt_shift_toggle";
              };

              track-layout = _ "global";
            };
          };

          binds =
            let
              a = config.lib.niri.actions;
            in
            {
              # --- Columns ---
              "${cfg.binds.mod}+H".action = _ a.focus-column-left;
              "${cfg.binds.mod}+J".action = _ a.focus-window-down;
              "${cfg.binds.mod}+K".action = _ a.focus-window-up;
              "${cfg.binds.mod}+L".action = _ a.focus-column-right;

              "${cfg.binds.mod}+MouseBack".action = _ a.focus-column-left;
              "${cfg.binds.mod}+MouseForward".action = _ a.focus-column-right;

              # --- Workspaces ---
              "${cfg.binds.mod}+U".action = _ a.focus-workspace-down;
              "${cfg.binds.mod}+I".action = _ a.focus-workspace-up;

              "${cfg.binds.mod}+WheelScrollDown" = {
                action = _ a.focus-workspace-down;
                cooldown-ms = _ 150;
              };
              "${cfg.binds.mod}+WheelScrollUp" = {
                action = _ a.focus-workspace-up;
                cooldown-ms = _ 150;
              };

              # --- Monitors (Y/O flank the U/I workspace keys) ---
              "${cfg.binds.mod}+Y".action = _ a.focus-monitor-left;
              "${cfg.binds.mod}+O".action = _ a.focus-monitor-right;
              "${cfg.binds.mod}+Shift+Y".action = _ a.move-column-to-monitor-left;
              "${cfg.binds.mod}+Shift+O".action = _ a.move-column-to-monitor-right;

              # --- Moving stuff ---
              "${cfg.binds.mod}+Shift+H".action = _ a.move-column-left;
              "${cfg.binds.mod}+Shift+J".action = _ a.move-window-down;
              "${cfg.binds.mod}+Shift+K".action = _ a.move-window-up;
              "${cfg.binds.mod}+Shift+L".action = _ a.move-column-right;

              # --- Resizing windows ----
              "${cfg.binds.mod}+Left".action = _ (a.set-column-width "-10%");
              "${cfg.binds.mod}+Right".action = _ (a.set-column-width "+10%");
              "${cfg.binds.mod}+Up".action = _ (a.set-window-height "-10%");
              "${cfg.binds.mod}+Down".action = _ (a.set-window-height "+10%");

              # --- Windows and columns manipulation ---
              "${cfg.binds.mod}+F".action = _ a.maximize-column;
              "${cfg.binds.mod}+Shift+F".action = _ a.fullscreen-window;
              "${cfg.binds.mod}+T".action = _ a.toggle-window-floating;
              "${cfg.binds.mod}+R".action = _ a.switch-preset-column-width;
              "${cfg.binds.mod}+Comma".action = _ a.consume-or-expel-window-right;

              # --- Workspaces ---
              "${cfg.binds.mod}+Tab".action = _ a.focus-workspace-previous;

              "${cfg.binds.mod}+1".action = _ (a.focus-workspace 1);
              "${cfg.binds.mod}+2".action = _ (a.focus-workspace 2);
              "${cfg.binds.mod}+3".action = _ (a.focus-workspace 3);
              "${cfg.binds.mod}+4".action = _ (a.focus-workspace 4);
              "${cfg.binds.mod}+5".action = _ (a.focus-workspace 5);
              "${cfg.binds.mod}+6".action = _ (a.focus-workspace 6);
              "${cfg.binds.mod}+7".action = _ (a.focus-workspace 7);
              "${cfg.binds.mod}+8".action = _ (a.focus-workspace 8);
              "${cfg.binds.mod}+9".action = _ (a.focus-workspace 9);

              # --- Apps ---
              "${cfg.binds.mod}+Q".action = _ a.close-window;
              "${cfg.binds.mod}+W".action = _ a.toggle-overview;
              "${cfg.binds.mod}+Return".action = _ (a.spawn config.home.sessionVariables.TERMINAL);

              "XF86Display" = {
                action = _ (a.spawn [ "toggle-edp" ]);
                allow-when-locked = _ true;
              };
              "Mod+F7" = {
                action = _ (a.spawn [ "toggle-edp" ]);
                allow-when-locked = _ true;
              };
            };
        };
      };
    }
    # |----------------------------------------------------------------------| #
    (mkIf cfg.hdr.enable {
      home.packages = [ niriHdrToggle ];

      programs.niri.settings.binds."${cfg.hdr.bind}".action = _ (
        config.lib.niri.actions.spawn [ "niri-hdr-toggle" ]
      );

      # NOTE: ordered before niri.service so a leftover `on` never flashes
      # HDR at login
      systemd.user.services.niri-hdr-reset = {
        Unit = {
          Description = _ "Reset niri HDR to auto and re-render its output block";
          Before = _ [ "graphical-session-pre.target" ];
        };
        Service = {
          Type = _ "oneshot";
          Environment = _ [ "NIRI_HDR_QUIET=1" ];
          ExecStart = _ "${lib.getExe niriHdrToggle} off";
        };
        Install.WantedBy = _ [ "graphical-session-pre.target" ];
      };
    })
    # |----------------------------------------------------------------------| #
    (mkIf (cfg.hdr.enable && cfg.hdr.dmsOutputsFile != null) {
      systemd.user.paths.niri-hdr-sync = {
        Unit = {
          Description = _ "Watch DMS's outputs.kdl for the niri HDR output block";
          PartOf = _ [ "graphical-session.target" ];
        };
        Path.PathChanged = _ cfg.hdr.dmsOutputsFile;
        Install.WantedBy = _ [ "graphical-session.target" ];
      };

      systemd.user.services.niri-hdr-sync = {
        Unit.Description = _ "Re-render the niri HDR output block from DMS's outputs.kdl";
        Service = {
          Type = _ "oneshot";
          Environment = _ [ "NIRI_HDR_QUIET=1" ];
          ExecStart = _ "${lib.getExe niriHdrToggle} sync";
        };
      };
    })
    # |----------------------------------------------------------------------| #
    # NOTE: guarded, a window rule without matches applies to every window
    (mkIf (cfg.vrr.appIds != [ ]) {
      programs.niri.settings.window-rules = [
        {
          matches = map (app-id: { inherit app-id; }) cfg.vrr.appIds;
          variable-refresh-rate = _ true;
        }
      ];
    })
    # |----------------------------------------------------------------------| #
    (mkIf cfg.binds.dms.enable {
      programs.niri.settings.binds =
        let
          a = config.lib.niri.actions;
          dms =
            cmd:
            _ (
              a.spawn (
                [
                  "dms"
                  "ipc"
                  "call"
                ]
                ++ cmd
              )
            );
        in
        {
          "Ctrl+Alt+Q".action = dms [
            "powermenu"
            "toggle"
          ];

          # DMS toggles
          "${cfg.binds.mod}+Space".action = dms [
            "spotlight"
            "toggle"
          ];
          "${cfg.binds.mod}+V".action = dms [
            "clipboard"
            "toggle"
          ];
          "${cfg.binds.mod}+M".action = dms [
            "processlist"
            "toggle"
          ];
          "${cfg.binds.mod}+P".action = dms [
            "notepad"
            "toggle"
          ];
          "${cfg.binds.mod}+Shift+Q".action = dms [
            ""
            "toggle"
          ];
          "${cfg.binds.mod}+N".action = dms [
            "notifications"
            "toggle"
          ];
          "Ctrl+Alt+L".action = dms [
            "lock"
            "lock"
          ];

          # --- Media keys via DMS IPC ---
          "XF86AudioRaiseVolume" = {
            action = dms [
              "audio"
              "increment"
              "5"
            ];
            allow-when-locked = _ true;
          };
          "XF86AudioLowerVolume" = {
            action = dms [
              "audio"
              "decrement"
              "5"
            ];
            allow-when-locked = _ true;
          };
          "XF86AudioMute" = {
            action = dms [
              "audio"
              "mute"
            ];
            allow-when-locked = _ true;
          };
          "XF86AudioMicMute" = {
            action = dms [
              "audio"
              "micmute"
            ];
            allow-when-locked = _ true;
          };

          # Media playback via DMS (MPRIS)
          "XF86AudioPlay".action = dms [
            "mpris"
            "playPause"
          ];
          "XF86AudioPause".action = dms [
            "mpris"
            "pause"
          ];
          "XF86AudioNext".action = dms [
            "mpris"
            "next"
          ];
          "XF86AudioPrev".action = dms [
            "mpris"
            "previous"
          ];
          "XF86AudioStop".action = dms [
            "mpris"
            "stop"
          ];

          "XF86MonBrightnessUp".action = dms [
            "brightness"
            "increment"
            "10"
            ""
          ];
          "XF86MonBrightnessDown".action = dms [
            "brightness"
            "decrement"
            "10"
            ""
          ];
        };
    })
    # |----------------------------------------------------------------------| #
    (mkIf cfg.binds.screenshot.enable {
      home.packages = [ screenshot ];

      xdg.desktopEntries = {
        screenshot-region = {
          name = "Screenshot (Region)";
          genericName = "Screenshot";
          comment = "Select a region and annotate it with satty";
          exec = "screenshot --delay 0.4 region";
          icon = "applets-screenshooter";
          terminal = false;
          categories = [
            "Graphics"
            "Utility"
          ];
          mimeType = [ ];
        };
        screenshot-full = {
          name = "Screenshot (Full)";
          genericName = "Screenshot";
          comment = "Capture the entire compositor and annotate it with satty";
          exec = "screenshot --delay 0.4 full";
          icon = "applets-screenshooter";
          terminal = false;
          categories = [
            "Graphics"
            "Utility"
          ];
          mimeType = [ ];
        };
        screenshot-output = {
          name = "Screenshot (Focused Output)";
          genericName = "Screenshot";
          comment = "Capture the focused output and annotate it with satty";
          exec = "screenshot --delay 0.4 output";
          icon = "applets-screenshooter";
          terminal = false;
          categories = [
            "Graphics"
            "Utility"
          ];
          mimeType = [ ];
        };
      };

      programs.niri.settings = {
        # NOTE: satty registers as com.gabm.satty — keep it floating so the
        # annotation UI doesn't get tiled into the scrolling layout.
        window-rules = [
          {
            matches = [ { app-id = "^com\\.gabm\\.satty$"; } ];
            open-floating = _ true;
          }
        ];

        binds =
          let
            a = config.lib.niri.actions;
          in
          {
            # Region select → satty
            "Print".action = _ (
              a.spawn [
                "screenshot"
                "region"
              ]
            );
            # Full compositor → satty
            "Ctrl+Print".action = _ (
              a.spawn [
                "screenshot"
                "full"
              ]
            );
            # Focused output → satty
            "Alt+Print".action = _ (
              a.spawn [
                "screenshot"
                "output"
              ]
            );
          };
      };
    })
    # |----------------------------------------------------------------------| #
  ]);

  meta.maintainers = with localFlake.lib.maintainers; [ tsandrini ];
}
