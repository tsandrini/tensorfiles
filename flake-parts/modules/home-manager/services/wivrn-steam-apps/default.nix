# --- flake-parts/modules/home-manager/services/wivrn-steam-apps/default.nix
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
    types
    literalExpression
    ;
  inherit (localFlake.lib.modules) mkOverrideAtHmModuleLevel;

  cfg = config.tensorfiles.hm.services.wivrn-steam-apps;
  _ = mkOverrideAtHmModuleLevel;

  package = pkgs.writers.writePython3Bin "wivrn-steam-apps" {
    # NOTE: formatted for black's line length, like the repo's other scripts
    flakeIgnore = [
      "E203"
      "E501"
      "W503"
    ];
  } (builtins.readFile ./wivrn-steam-apps.py);
in
{
  options.tensorfiles.hm.services.wivrn-steam-apps = {
    enable = mkEnableOption ''
      Lists the installed Steam VR games in the WiVRn headset launcher.

      WiVRn reads Steam games from Steam's `config/steamapps.vrmanifest`,
      which Steam no longer keeps up to date
      (<https://github.com/WiVRn/WiVRn/issues/633>). A user service instead
      reads the installed apps of every Steam library and their VR support
      flags from Steam's local `appcache/appinfo.vdf`, and writes one desktop
      entry per VR game (`wivrn-steam-<appid>.desktop`, tagged `X-WiVRn-VR`,
      hidden from desktop menus) into `$XDG_DATA_HOME/applications`. It runs
      at login and whenever Steam rewrites its library list or app cache, and
      removes the entries of uninstalled games. Fully local, nothing is
      fetched.

      Games with optional VR support are listed too. An entry only has an
      icon when Steam has the game's `.ico` cached. See
      `tensorfiles.services.wivrn` for the server.
    '';

    steamRoot = mkOption {
      type = types.str;
      default = "${config.xdg.dataHome}/Steam";
      defaultText = literalExpression ''"''${config.xdg.dataHome}/Steam"'';
      description = ''
        Steam's data directory, the one holding `appcache/` and `steamapps/`.
      '';
    };
  };

  config = mkIf cfg.enable {
    home.packages = [ package ];

    systemd.user.services.wivrn-steam-apps = {
      Unit.Description = _ "Publish installed Steam VR games to the WiVRn launcher";
      Service = {
        Type = _ "oneshot";
        ExecStart = _ "${lib.getExe package} --steam-root ${lib.escapeShellArg cfg.steamRoot}";
      };
      Install.WantedBy = [ "default.target" ];
    };

    systemd.user.paths.wivrn-steam-apps = {
      Unit.Description = _ "Watch Steam's library list and app cache for the WiVRn launcher";
      Path.PathChanged = [
        "${cfg.steamRoot}/steamapps/libraryfolders.vdf"
        "${cfg.steamRoot}/appcache/appinfo.vdf"
      ];
      Install.WantedBy = [ "default.target" ];
    };
  };

  meta.maintainers = with localFlake.lib.maintainers; [ tsandrini ];
}
