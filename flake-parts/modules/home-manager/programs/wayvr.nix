# --- flake-parts/modules/home-manager/programs/wayvr.nix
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
    mkEnableOption
    mkOption
    mkPackageOption
    types
    escapeShellArg
    ;
  inherit (localFlake.lib.modules) isModuleLoadedAndEnabled;

  cfg = config.tensorfiles.hm.programs.wayvr;

  dmsCheck = isModuleLoadedAndEnabled config "tensorfiles.hm.programs.dank-material-shell";
  profiled = cfg.dmsProfile != null;

  launcher = pkgs.writeShellApplication {
    name = "wayvr-session";
    runtimeInputs = [
      config.programs.dank-material-shell.package
      pkgs.coreutils
      pkgs.gnugrep
      pkgs.gnused
      cfg.package
    ];
    text = ''
      profile=${escapeShellArg cfg.dmsProfile}

      status=$(dms ipc call outputs status 2>/dev/null) || status=""
      auto=$(sed -n 's/^auto: //p' <<<"$status")
      prev=$(sed -n 's/^active: //p' <<<"$status")

      restore() {
        if [ "$auto" = on ]; then
          dms ipc call outputs toggleAuto >/dev/null || true
        elif [ -n "$prev" ] && [ "$prev" != none ] && [ "$prev" != "$profile" ]; then
          dms ipc call outputs setProfile "$prev" >/dev/null || true
        fi
      }

      if [ -n "$status" ]; then
        trap restore EXIT
        # NOTE: setProfile is refused while DMS selects profiles automatically
        if [ "$auto" = on ]; then
          dms ipc call outputs toggleAuto >/dev/null || true
        fi
        # NOTE: before WayVR starts, it breaks on output changes while running;
        # setProfile answers before DMS has written the layout and niri reloaded
        if dms ipc call outputs setProfile "$profile" | grep -q PROFILE_SET_SUCCESS; then
          for _ in $(seq 20); do
            dms ipc call outputs status | grep -qxF "active: $profile" && break
            sleep 0.5
          done
          sleep 2
        else
          echo "wayvr-session: DMS display profile '$profile' was not applied" >&2
        fi
      fi

      wayvr "$@"
    '';
  };

  desktopItem = pkgs.makeDesktopItem {
    name = "wayvr-session";
    desktopName = "WayVR";
    comment = "Desktop in VR, in its own DMS display profile while it runs";
    exec = "wayvr-session";
    icon = "wayvr";
    categories = [
      "Utility"
      "X-WiVRn-VR"
    ];
    # NOTE: WiVRn's launcher ignores NoDisplay; hides it from desktop menus only
    noDisplay = true;
  };

  # upstream's entry swapped for the wrapper's, so launchers list WayVR once
  profiledPackage = pkgs.symlinkJoin {
    name = "wayvr-session";
    paths = [
      cfg.package
      launcher
      desktopItem
    ];
    postBuild = ''
      rm "$out/share/applications/wayvr.desktop"
    '';
  };
in
{
  options.tensorfiles.hm.programs.wayvr = {
    enable = mkEnableOption ''
      Installs WayVR, which shows the Wayland desktop (screens, windows, a
      keyboard) inside VR on top of any OpenXR runtime. Its desktop entry
      carries `X-WiVRn-VR`, so it is listed in the WiVRn headset launcher
      (see `tensorfiles.services.wivrn`).

      WayVR keeps its own settings (pointer, capture, layout) in
      `$XDG_CONFIG_HOME/wayvr/conf.d/zz-saved-config.json5` and rewrites the
      file itself, so they are left to its settings panel.
    '';

    package = mkPackageOption pkgs "wayvr" { };

    dmsProfile = mkOption {
      type = types.nullOr types.str;
      default = null;
      example = "VR";
      description = ''
        DankMaterialShell display profile to switch to while WayVR runs, by
        name (create it in DMS's display settings). A desktop that reads well
        on a monitor is usually too dense for a headset, and WayVR can't
        follow output changes made while it runs, so the launcher turns DMS's
        automatic profile selection off, activates this profile and waits for
        it before WayVR starts. On exit it restores the previous profile, or
        automatic selection if that was on. Display changes made in DMS while
        WayVR runs still break its screens until it restarts.

        Requires `tensorfiles.hm.programs.dank-material-shell`; when `null`,
        upstream's plain launcher entry is installed instead.
      '';
    };
  };

  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = !profiled || dmsCheck;
        message = "tensorfiles.hm.programs.wayvr.dmsProfile switches DMS display profiles and needs tensorfiles.hm.programs.dank-material-shell.";
      }
    ];

    home.packages = [ (if profiled then profiledPackage else cfg.package) ];
  };

  meta.maintainers = with localFlake.lib.maintainers; [ tsandrini ];
}
