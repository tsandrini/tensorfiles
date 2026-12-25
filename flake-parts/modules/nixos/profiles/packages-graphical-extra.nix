# --- flake-parts/modules/nixos/profiles/packages-graphical-extra.nix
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
{ localFlake, inputs }:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib) mkIf mkMerge mkEnableOption;
  inherit (localFlake.lib.modules) mkOverrideAtProfileLevel;

  cfg = config.tensorfiles.profiles.packages-graphical-extra;
  _ = mkOverrideAtProfileLevel;
in
{
  options.tensorfiles.profiles.packages-graphical-extra = {
    enable = mkEnableOption ''
      Enables NixOS module that configures/handles the packages-graphical-extra system profile.

      **Packages-graphical-extra layer**
    '';
  };

  imports = [
    inputs.nix-index-database.nixosModules.nix-index
  ];

  config = mkIf cfg.enable (mkMerge [
    # |----------------------------------------------------------------------| #
    {
      environment.systemPackages = with pkgs; [
        # --- BROWSERS ---
        ungoogled-chromium # An open source web browser from Google, with dependencies on Google web services removed

        # --- DOCUMENTS & OFFICE ---
        # TODO broken in nixpkgs: its orjson lock wants the missing meteorjson
        # anki # Spaced repetition flashcard program
        gnucash # Free software for double entry accounting
        libreoffice # Comprehensive, professional-quality productivity suite, a variant of openoffice.org
        obsidian # A knowledge base that works on top of a local folder of plain text Markdown files
        texliveFull # TeX Live environment
        zathura # A highly customizable and functional PDF viewer
        zotero # Collect, organize, cite, and share your research sources
        # todoist # Todoist CLI Client
        # todoist-electron # The official Todoist electron app

        # --- SOCIALS ---
        element-desktop # A feature-rich client for Matrix.org
        signal-desktop # Private, simple, and secure messenger
        slack # Desktop client for Slack
        zoom-us # Player for Z-Code, TADS and HUGO stories or games
        # beeper # Universal chat app.
        # spotify # Play music from the Spotify music service
        # vesktop # Alternate client for Discord with Vencord built-in

        # --- DATABASES ---
        # TODO broken in nixpkgs: build script fails on node 26
        # mqtt-explorer # An all-round MQTT client that provides a structured topic overview
        mqttui # Terminal client for MQTT
        mqttx # Powerful cross-platform MQTT 5.0 Desktop, CLI, and WebSocket client tools
        # TODO broken in nixpkgs: flask-principal does not build
        # pgadmin4-desktopmode # Administration and development platform for PostgreSQL. Desktop Mode
        wireshark # Powerful network protocol analyzer

        # --- MULTIMEDIA ---
        obs-studio # Free and open source software for video recording and live streaming
        mpv # General-purpose media player, fork of MPlayer and mplayer2

        # --- MISC & TOOLS ---
        # TODO: https://github.com/NixOS/nixpkgs/issues/454826
        # rpi-imager # Raspberry Pi Imaging Utility
        virt-viewer # Viewer for remote virtual machines
        vscode-fhs # Wrapped variant of vscode which launches in a FHS compatible environment.
        # lapack # openblas with just the LAPACK C and FORTRAN ABI

        # github-desktop # GitHub Desktop
        # winbox4 # Graphical configuration utility for RouterOS-based devices
        hoppscotch # Open source API development ecosystem
      ];

      # NOTE: zotero's bundled Gecko runtime (ESR 140, EOL 2026-10-13)
      # NOTE: sole definition — nixpkgs.config lists don't merge, last def wins
      nixpkgs.config.permittedInsecurePackages = [
        "firefox-esr-140-bin-unwrapped-140.17.0esr"
      ];

      programs.winbox = {
        enable = _ true;
        package = _ pkgs.winbox4;
      };
      programs.nix-index-database.comma.enable = true;
    }
    # |----------------------------------------------------------------------| #
  ]);

  meta.maintainers = with localFlake.lib.maintainers; [ tsandrini ];
}
