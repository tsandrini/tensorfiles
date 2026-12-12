# --- flake-parts/modules/nixos/profiles/graphical-dms-niri.nix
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
  inherit (lib)
    mkIf
    mkMerge
    mkEnableOption
    mkOption
    literalExpression
    types
    ;
  inherit (localFlake.lib.modules) mkOverrideAtProfileLevel;

  cfg = config.tensorfiles.profiles.graphical-dms-niri;
  _ = mkOverrideAtProfileLevel;

  # NOTE: logind resets the VT (text mode, K_UNICODE) when the killed greeter's
  # session ends; niri must take control after that or keys reach the console
  greetd-niri-session = pkgs.writeShellApplication {
    name = "greetd-niri-session";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.jq
      pkgs.systemd
    ];
    text = ''
      for _ in $(seq 150); do
        if ! loginctl list-sessions --json=short | jq -e 'any(.[]; .class == "greeter")' >/dev/null; then
          exec env XDG_SESSION_TYPE=wayland niri-session
        fi
        sleep 0.1
      done
      echo "greeter session still present after 15 s, starting niri anyway" |
        systemd-cat -t greetd-niri-session -p warning
      exec env XDG_SESSION_TYPE=wayland niri-session
    '';
  };

  # NOTE: after a reboot only ssh works (Sunshine needs the session); greetd
  # serves any client on its socket and kills the greeter 5 s after start_session
  greetd-login = pkgs.writeShellApplication {
    name = "greetd-login";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.systemd
    ];
    text = ''
      shopt -s nullglob
      socks=(/run/greetd-*.sock)
      if [ "''${#socks[@]}" -ne 1 ]; then
        echo "greetd-login: expected one greetd socket in /run, found ''${#socks[@]}" >&2
        exit 1
      fi

      # NOTE: same command + env as the DMS greeter's Greetd.launch, but started
      # only once the greeter's session is gone
      if ! ${config.security.wrapperDir}/sudo -u ${config.services.greetd.settings.default_session.user} \
        ${pkgs.coreutils}/bin/env GREETD_SOCK="''${socks[0]}" \
        ${config.services.greetd.package}/bin/agreety --max-failures 3 \
        --cmd ${lib.getExe greetd-niri-session}; then
        echo "greetd-login: login failed; if greetd said 'a session is already being configured', run 'sudo systemctl restart greetd' and retry" >&2
        exit 1
      fi

      # agreety exits 0 after its last failed attempt too
      for _ in $(seq 15); do
        id=$(loginctl show-seat seat0 -p ActiveSession --value)
        if [ -n "$id" ] && [ "$(loginctl show-session "$id" -p Class --value)" = user ]; then
          echo "greetd-login: session $id ($(loginctl show-session "$id" -p Name --value)) is active on seat0"
          exit 0
        fi
        sleep 1
      done
      echo "greetd-login: no user session active on seat0 after 15 s, check 'loginctl'" >&2
      exit 1
    '';
  };
in
{
  options.tensorfiles.profiles.graphical-dms-niri = {
    enable = mkEnableOption ''
      TODO
    '';

    package = mkOption {
      type = types.package;
      default = pkgs.niri-unstable;
      defaultText = literalExpression "pkgs.niri-unstable";
      description = ''
        The niri package providing the greeter session. Keep it in sync with
        `tensorfiles.hm.programs.niri-flake.package` on the HM side.
      '';
    };
  };

  imports = [
    inputs.dank-greeter.nixosModules.default
    inputs.niri.nixosModules.niri
  ];

  config = mkIf cfg.enable (mkMerge [
    # |----------------------------------------------------------------------| #
    {
      tensorfiles = {
        profiles.minimal.enable = _ true;
        services.networking.networkmanager.enable = _ true;
        services.networking.resolved.enable = _ true;
      };

      networking.nftables.enable = _ true;
      networking.firewall.enable = _ true;

      environment.systemPackages = [
        # -- GENERAL PACKAGES --
        pkgs.libnotify # A library that sends desktop notifications to a notification daemon
        pkgs.notify-desktop # Little application that lets you send desktop notifications with one command
        pkgs.wl-clipboard # Command-line copy/paste utilities for Wayland
        pkgs.maim # A command-line screenshot utility
        pkgs.xxdiff # Graphical file and directories comparator and merge tool
        pkgs.networkmanagerapplet # need this to configure L2TP ipsec

        # -- UTILS NEEDED FOR INFO-CENTER --
        pkgs.clinfo # Print all known information about all available OpenCL platforms and devices in the system
        pkgs.mesa-demos # Test utilities for OpenGL
        pkgs.vulkan-tools # Khronos official Vulkan Tools and Utilities
        pkgs.wayland-utils # Wayland utilities (wayland-info)
        pkgs.aha # ANSI HTML Adapter

        # -- DMS + NIRI stuff --
        pkgs.i2c-tools # Set of I2C tools for Linux
        pkgs.seahorse # Application for managing encryption keys and passwords in the GnomeKeyring
        greetd-login # Log into the graphical session from ssh (`ssh -t <host> greetd-login`)
        # xwayland-satellite # Xwayland outside your Wayland compositor
      ];

      programs.xwayland = {
        enable = _ true;
        package = _ pkgs.xwayland-satellite;
      };

      programs.dms-greeter = {
        enable = _ true;
        configHome = _ "/home/tsandrini"; # TODO probably find a better way to do this
        compositor.name = _ "niri";
      };

      programs.ssh.startAgent = _ false; # NOTE: using gnome agent

      # NOTE: It's required to have the niri executable in $PATH to populate
      # the wayland-sessions for the dms-greeter. Niri itself will then
      # load any configuration provided by HM without any issues, but we
      # have to traverse from NixOS -> HM somehow.
      programs.niri = {
        enable = _ true;
        package = _ cfg.package;
      };

      services.accounts-daemon.enable = _ true; # Required to persist user info
      services.dbus.enable = _ true;
      security.polkit.enable = _ true;
      programs.dconf.enable = _ true;
      services.udisks2.enable = _ true; # udisks2, a DBus service that allows applications to query and manipulate storage devices.
      services.gvfs.enable = _ true; # GVfs, a userspace virtual filesystem.

      xdg.portal = {
        enable = _ true;
        extraPortals = [
          pkgs.xdg-desktop-portal-gtk # Desktop integration portals for sandboxed apps
          # pkgs.xdg-desktop-portal-wlr # xdg-desktop-portal backend for wlroots
          # pkgs.xdg-desktop-portal-gnome # Backend implementation for xdg-desktop-portal for the GNOME desktop environment
        ];
        # config.common.default = [
        #   "wlr"
        #   "gtk"
        # ];
      };

      environment.sessionVariables = {
        NIXOS_OZONE_WL = _ "1";
        QT_QPA_PLATFORMTHEME = _ "gtk3";
        XDG_CURRENT_DESKTOP = _ "niri";
        XDG_SESSION_DESKTOP = _ "niri";
      };

      hardware.i2c.enable = _ true; # Required to control brightness of external monitors

      # Power management and additional power statistics
      services.power-profiles-daemon.enable = _ true;
      services.upower.enable = _ true;

      # Pass various secret management to gnome keyring and autounlock after login
      services.gnome.gnome-keyring.enable = _ true; # provides Secret Service + keyring daemon
      security.pam.services.greetd.enableGnomeKeyring = _ true;
      security.pam.services.login.enableGnomeKeyring = _ true;

      services.pcscd.enable = _ true; # needed for gpg pinentry

      # AUDIO stuff
      services.pipewire = {
        enable = _ true;
        alsa.enable = _ true;
        pulse.enable = _ true;
        jack.enable = _ true;
      };
      security.rtkit.enable = _ true; # realtime audio scheduling

      programs.kdeconnect.enable = _ true; # Required to expose ports
      systemd.user.services.niri-flake-polkit.enable = _ false;
    }
    # |----------------------------------------------------------------------| #
    (mkIf config.hardware.nvidia.enabled {
      # NOTE: the driver's own "No VidMem Reuse" rules skip niri (~1 GiB VRAM),
      # https://niri-wm.github.io/niri/Nvidia.html
      environment.etc."nvidia/nvidia-application-profiles-rc.d/50-limit-free-buffer-pool-in-wayland-compositors.json".text =
        _ (
          builtins.toJSON {
            rules = [
              {
                pattern = {
                  feature = "procname";
                  matches = "niri";
                };
                profile = "Limit Free Buffer Pool On Wayland Compositors";
              }
            ];
            profiles = [
              {
                name = "Limit Free Buffer Pool On Wayland Compositors";
                settings = [
                  {
                    key = "GLVidHeapReuseRatio";
                    value = 0;
                  }
                ];
              }
            ];
          }
        );
    })
    # |----------------------------------------------------------------------| #
  ]);

  meta.maintainers = with localFlake.lib.maintainers; [ tsandrini ];
}
