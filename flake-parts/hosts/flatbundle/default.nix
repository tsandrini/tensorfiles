# --- flake-parts/hosts/flatbundle/default.nix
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
{ inputs }:
{
  config,
  pkgs,
  system,
  ...
}:
let
  # NOTE: only the recipe (version, hash) tracks the osu pin; deps come from the
  # system pkgs so the FHS env's glibc can load the system mesa
  osu-lazer-bin =
    pkgs.callPackage "${inputs.nixpkgs-osu-lazer-bin}/pkgs/by-name/os/osu-lazer-bin/package.nix"
      { };
  # pkgs-claude-code = import inputs.nixpkgs-claude-code {
  #   inherit system;
  #   config.allowUnfree = true;
  # };
in
{
  # -----------------
  # | SPECIFICATION |
  # -----------------
  # Model: Lenovo Thinkpad T14 Gen 1 Intel (20S1, i5-10210U)

  # --------------------------
  # | ROLES & MODULES & etc. |
  # --------------------------
  imports = [
    inputs.nixos-hardware.nixosModules.lenovo-thinkpad-t14-intel-gen1
    # NOTE: T14 chip cant handle this
    # inputs.nix-gaming.nixosModules.pipewireLowLatency
    inputs.nix-gaming.nixosModules.platformOptimizations
    inputs.ccdash.nixosModules.default

    ./hardware-configuration.nix
  ];

  # ------------------------------
  # | ADDITIONAL SYSTEM PACKAGES |
  # ------------------------------
  environment.systemPackages = [
    pkgs.libva-utils # Collection of utilities and examples for VA-API
    pkgs.docker-compose # Docker CLI plugin to define and run multi-container applications with Docker
    pkgs.tigervnc # Fork of tightVNC, made in cooperation with VirtualGL
    pkgs.screen # Window manager that multiplexes a physical terminal
    pkgs.picocom # Minimal dumb-terminal emulation program
    pkgs.cameractrls-gtk4 # Camera controls for Linux
    # pkgs.python3Packages.playwright # Python version of the Playwright testing and automation library
    # pkgs.playwright # Framework for Web Testing and Automation
    # pkgs.playwright-mcp # Playwright MCP server
    # pkgs.playwright-test # Framework for Web Testing and Automation

    # TODO: electron 39 brokey temporarily
    # pkgs.bitwarden-desktop # Secure and free password manager for all of your devices
    # pkgs.bitwarden-cli # Secure and free password manager for all of your devices
  ];

  # ---------------------
  # | ADDITIONAL CONFIG |
  # ---------------------
  tensorfiles = {
    profiles = {
      graphical-dms-niri.enable = true;

      packages-base.enable = true;
      packages-extra.enable = true;
      packages-graphical-extra.enable = true;
    };
    services.networking.ssh.enable = true;
    security.hardening.desktop.enable = true;
    # NOTE: required for optical media (external DVD drive)
    security.hardening.base.allowedKernelModules = [ "udf" ];

    system.oom-killer = {
      enable = true;
      notifications = true;
    };

    security.agenix.enable = true;
    networking.ssh-aliases.enable = true;

    services.backup.restic.admin = {
      enable = true;
      user = "tsandrini";
      repositories = {
        remotebundle = { };
        blehbundle = { };
        pupibundle = { };
      };
    };

    # Use the `nh` garbage collect to also collect .direnv and XDG profiles
    # roots instead of the default ones.
    tasks.nix-garbage-collect.enable = false;
    programs.nh.enable = true;

    system.users.usersSettings."root" = {
      agenixPassword.enable = true;
    };
    system.users.usersSettings."tsandrini" = {
      isSudoer = true;
      isNixTrusted = true;
      agenixPassword.enable = true;
      extraGroups = [
        "video"
        "camera"
        "audio"
        "networkmanager"
        "input"
        "docker"
        "dialout"
        "cdrom" # NOTE: required for cdemu (/dev/vhba_ctl)
      ];
    };
  };

  services.openssh.openFirewall = false;
  tensorfiles.networking.firewall.subnets-firewall = {
    nixosPassthrough = {
      allowedTCPPorts = [
        #
      ];
    };
    defaultSubnets = {
      allowedTCPPorts = config.services.openssh.ports ++ [
        # WG
        51820
        51821
        # Dev ports
        8000
        8080
        8081
        5173
        # android wireless ADB
        43669
      ];
      allowedUDPPorts = [
        # WG
        51820
        51821
        # Dev ports
        8000
        8080
        8081
        5173
        # android wireless ADB
        43669
      ];
    };
  };

  # NOTE: lets the HM `claude` wrapper load the ccdash channel without the
  # dev-channel dialog (replaces Anthropic's default channel allowlist)
  programs.ccdash.channel.allow = true;

  programs.nh.flake = "/home/tsandrini/ProjectBundle/tsandrini/tensorfiles";
  programs.nh.clean.enable = false; # NOTE We have enough space buddy

  programs.fish.enable = true;
  users.defaultUserShell = pkgs.bash;

  programs.bash = {
    interactiveShellInit = ''
      # NOTE -z IN_NIX_SHELL: nix-shell/nix develop set up their env in the rcfile
      # sourced *after* this file; exec'ing fish here would skip it
      if [[ $(${pkgs.procps}/bin/ps --no-header --pid=$PPID --format=comm) != "fish" && -z ''${BASH_EXECUTION_STRING} && -z ''${IN_NIX_SHELL} ]]
      then
        shopt -q login_shell && LOGIN_OPTION='--login' || LOGIN_OPTION=""
        exec ${pkgs.fish}/bin/fish $LOGIN_OPTION
      fi
    '';
  };

  hardware.graphics.enable32Bit = true;
  programs.steam = {
    enable = true;
    platformOptimizations.enable = true;
    extraPackages = [
      pkgs.gamescope
      pkgs.xwayland-run
    ];
  };

  services.xl2tpd.enable = true;
  services.strongswan = {
    enable = true;
    secrets = [ "ipsec.d/ipsec.nm-l2tp.secrets" ];
  };

  # services.avahi = {
  #   enable = true;
  #   nssmdns4 = true;
  #   openFirewall = true;
  # };
  #
  # services.printing = {
  #   enable = true;
  #   drivers = [
  #     pkgs.cups-filters # Backends, and other software that was once part of the core CUPS distribution
  #     pkgs.cups-browsed # Daemon for browsing the Bonjour broadcasts of shared, remote CUPS printers
  #     pkgs.gutenprint # Ghostscript and cups printer drivers
  #     pkgs.hplip # Print, scan and fax HP drivers for Linux
  #   ];
  # };

  virtualisation.docker = {
    enable = true;
    autoPrune.enable = true;
  };

  services.tailscale.enable = true;
  networking.wireguard.enable = true;

  services.udev.packages = [
    pkgs.qmk
    pkgs.qmk-udev-rules
    pkgs.qmk_hid
    pkgs.via
    pkgs.vial
  ];

  services.envfs.enable = true;

  home-manager.users."tsandrini" = {
    imports = [
      inputs.mcp-servers-nix.homeManagerModules.default
    ];

    tensorfiles.hm = {
      programs.dank-calendar.enable = true;
      profiles.graphical-dms-niri.enable = true;
      programs.pywal.enable = true;
      # TODO broken in nixpkgs: package metadata check fails
      # services.pywalfox-native.enable = true;

      profiles.accounts.tsandrini.enable = true;
      security.agenix.enable = true;
      programs.editors.emacs-doom.enable = true;
      services.keepassxc.enable = true;
      services.ccdash = {
        enable = true;
        power.suspend = true;
        worktrees.sync = true;
        shells.enable = true;
      };

      programs.claude-code = {
        enable = true;
        mikrotikLookup.enable = true;
        homeAssistant.enable = true;
      };
    };

    services.syncthing = {
      enable = true;
      tray.enable = true;
    };

    home.sessionVariables = {
      DEFAULT_USERNAME = "tsandrini";
      DEFAULT_MAIL = "t@tsandrini.sh";
    };
    programs.git.signing.key = "3E83AD690FA4F657!"; # pragma: allowlist secret

    programs.mcp.enable = true;

    mcp-servers.programs = {
      playwright.enable = true;
      playwright.args = [ "--headless" ];
      # TODO broken in nixpkgs: fastmcp test fails
      # nixos.enable = true;
      # TODO broken in mcp-servers-nix: package metadata version check fails
      # time.enable = true;
      # fetch.enable = true;
      # everything.enable = true;
      # github.enable = true;
    };

    programs.ssh.includes = [
      "${inputs.meteopress-radar-radar_deploy}/ssh/radars"
      "${inputs.meteopress-radar-radar_deploy}/ssh/dev"
      "${inputs.meteopress-radar-radar_deploy}/ssh/vilekula"
    ];

    home.packages = [
      osu-lazer-bin
      pkgs.olympus
      # TODO marked insecure in nixpkgs: vendored Electron 39 is EOL
      # pkgs.keybase-gui # Keybase official GUI
      pkgs.kbfs # Keybase filesystem
      pkgs.teams-for-linux # Unofficial Microsoft Teams client for Linux
      pkgs.prismlauncher # Free, open source launcher for Minecraft
      # TODO broken in nixpkgs: npm-lockfile-fix does not build
      # pkgs.drawio # Desktop version of draw.io for creating diagrams
      pkgs.bitwarden-desktop
      pkgs.darktable # Virtual lighttable and darkroom for photographers
      pkgs.rawtherapee # RAW converter and digital photo processing software
      pkgs.google-clasp # Develop Apps Script Projects locally
      pkgs.moonlight-qt # Client for the Sunshine remote console on krupikbundle

      # --- LLM garbage ---
      # NOTE: claude-code ecosystem CLIs come from tensorfiles.hm.programs.claude-code (extraPackages)
      inputs.llm-agents.packages.${system}.codex # OpenAI Codex CLI - a coding agent that runs locally on your computer
      # inputs.llm-agents.packages.${system}.claude-desktop # Desktop application for Claude.ai
    ];
  };
}
