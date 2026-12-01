# --- flake-parts/modules/home-manager/services/ccdash.nix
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
{
  localFlake,
  inputs,
  secretsPath,
}:
{
  config,
  lib,
  hostName,
  ...
}:
let
  inherit (lib)
    getExe
    mkEnableOption
    mkIf
    mkMerge
    mkOption
    types
    ;
  inherit (builtins) pathExists;
  inherit (localFlake.lib.modules) mkOverrideAtHmModuleLevel isModuleLoadedAndEnabled;

  cfg = config.tensorfiles.hm.services.ccdash;
  claudeCodeCfg = config.tensorfiles.hm.programs.claude-code;
  _ = mkOverrideAtHmModuleLevel;

  dmsCheck = isModuleLoadedAndEnabled config "tensorfiles.hm.programs.dank-material-shell";
  niriCheck = isModuleLoadedAndEnabled config "tensorfiles.hm.programs.niri-flake";

  tokenSecret = cfg.hub.tokenSecretPath;
  tokenCheck =
    (isModuleLoadedAndEnabled config "tensorfiles.hm.security.agenix")
    && pathExists (secretsPath + "/${tokenSecret}.age");

  ccstatuslineCheck =
    (isModuleLoadedAndEnabled config "tensorfiles.hm.programs.claude-code")
    && claudeCodeCfg.statusline.enable;
in
{
  options.tensorfiles.hm.services.ccdash = {
    enable = mkEnableOption ''
      the ccdash collector: reports this machine's Claude Code sessions to
      the hub (pupibundle), with the Claude Code hooks feeding it and the
      statusline wrapper (kept in front of ccstatusline when that is
      enabled). Needs the collector token secret (`hub.tokenSecretPath`)
      and the `tensorfiles.hm.security.agenix` backend; stays off until the
      secret exists
    '';

    hub = {
      url = mkOption {
        type = types.str;
        default = "wss://ccdash.home.tsandrini.sh/collect";
        description = "The hub's `/collect` endpoint.";
      };

      tokenSecretPath = mkOption {
        type = types.str;
        default = "common/ccdash-collector-token-${hostName}";
        description = ''
          Secret holding this machine's collector token (the hub lists it
          under this host name), relative to the secrets dir and without
          the `.age` suffix.
        '';
      };
    };

    channel.enable = mkOption {
      type = types.bool;
      default = true;
      description = ''
        Whether to start interactive Claude Code sessions with the ccdash
        channel, so the web UI can reply to them. Needs
        `programs.ccdash.channel.allow` on the NixOS host, otherwise Claude
        Code skips the channel.
      '';
    };

    sync.enable = mkOption {
      type = types.bool;
      default = true;
      description = ''
        Whether this machine's Claude Code state (sessions, rewind
        checkpoints, plans, tasks, pasted content, the prompt history) is
        kept in step with the hub, so a session ended here resumes on the
        other workstations; the hub also refuses prompts in a session open
        on another machine. Replaces handoff's former `[claude]` unit.
      '';
    };

    attachments.enable = mkOption {
      type = types.bool;
      default = true;
      description = ''
        Whether the files attached to prompts in the ccdash panel (photos,
        screenshots, documents) are fetched to this machine for its
        sessions, and Claude Code may read them there without asking.
      '';
    };

    transcribe = {
      enable = mkEnableOption ''
        putting recordings into words on this machine with whisper.cpp:
        the panel's dictation, and what is said in recordings and videos
        attached to a prompt. Fetches the model (466 MB) and wants a
        processor with some cores, so it is for the desktops
      '';

      language = mkOption {
        type = types.str;
        default = "auto";
        example = "cs";
        description = ''
          The language spoken, as whisper names it; `auto` tells from the
          first seconds, which goes wrong more often on a short sentence.
        '';
      };
    };

    video.enable = mkEnableOption ''
      cutting still frames with ffmpeg from videos attached to a prompt in
      the panel, which Claude cannot watch
    '';

    power.lock = mkOption {
      type = types.bool;
      default = true;
      description = ''
        Whether the ccdash panel may lock this machine's graphical session
        (Machines › the machine › Lock, also on its card while the session
        is unlocked), through logind, which DankMaterialShell answers.
      '';
    };

    power.suspend = mkOption {
      type = types.bool;
      default = false;
      description = ''
        Whether the ccdash panel may suspend this machine (Machines › the
        machine › Suspend). The hub wakes it again with a wake-on-LAN magic
        packet when it shares a network with the machine's wired card, or
        through the hub's `wake.via` for a machine elsewhere.
      '';
    };

    telemetry.enable = mkOption {
      type = types.bool;
      default = true;
      description = ''
        Whether Claude Code exports OpenTelemetry metrics and events to the
        collector (loopback only), which forwards the kept records to the
        hub for tokens, cache hits, API latency, commits and edit decisions
        in the analytics view.
      '';
    };

    worktrees.sync = mkOption {
      type = types.bool;
      default = false;
      description = ''
        Whether the worktrees of sessions
        (`<repository>/.claude/worktrees/<name>`) travel to the other
        workstations as units of their own of the workspace sync, with
        their uncommitted files, staged state and branch (ccdash H16.4).
        One removed on a workstation is removed on the others too, each
        copy once nothing is lost with it. The hub needs
        `services.ccdash-hub.worktrees.sync` too.
      '';
    };

    shells.enable = mkOption {
      type = types.bool;
      default = false;
      description = ''
        Whether this workstation keeps shells for the hub's panel: a
        terminal next to a session and on the Terminals page, and Run on
        the commands Claude suggests, which puts each at the prompt unsent
        (ccdash H18). tmux keeps them, so they outlive the browser and a
        restart of the collector. Whoever holds a token of the panel has a
        shell as this user with it.
      '';
    };

    workspace = {
      enable = mkOption {
        type = types.bool;
        default = true;
        description = ''
          Whether `~/ProjectBundle` is kept in step with the other
          workstations through the hub (ccdash H9): every repository and
          plain directory under it is snapshotted as it changes, the other
          machines fast-forward or merge, conflicts land as git markers plus
          an entry in the panel. Replaces handoff; the lists below are
          handoff's `config.toml` carried over as the starting configuration
          (the hub's wins once it exists, edited in the panel).
        '';
      };

      include = mkOption {
        type = types.listOf types.str;
        default = [
          "meteopress/*"
          "PesekMudra/*"
          "tsandrini/*"
          "second-foundation/*"
          "Sarianille/*"
          "tcy-digital/*"
        ];
        description = "Globs on unit ids (`<bundle>/<repo>`) that travel.";
      };

      exclude = mkOption {
        type = types.listOf types.str;
        default = [
          # third-party clones: clone them per machine, push branches to the fork
          "tsandrini/nixpkgs"
          "tsandrini/yosys"
          # stubs, backups and variants
          "*_bkp"
          "*-bkp"
          "tsandrini/immutable-insights-aaaa"
          "tsandrini/immutable-insights-main"
          "tsandrini/blog"
          "tsandrini/emilek-stonks-peepogamba"
        ];
        description = "Globs on unit ids that never travel.";
      };
    };

    binds = {
      dash = mkOption {
        type = types.str;
        default = "Mod+C";
        description = "niri bind toggling the ccdash tab of the DMS dash.";
      };

      focusWaiting = mkOption {
        type = types.str;
        default = "Mod+Shift+C";
        description = ''
          niri bind focusing the session that has waited longest on you
          (permission prompts first).
        '';
      };
    };
  };

  imports = [ inputs.ccdash.homeModules.default ];

  config = mkIf cfg.enable (mkMerge [
    # |----------------------------------------------------------------------| #
    {
      warnings = lib.optional (!tokenCheck) ''
        tensorfiles.hm.services.ccdash: the collector token secret
        ${tokenSecret}.age is missing, ccdash stays off on ${hostName}.
      '';
    }
    # |----------------------------------------------------------------------| #
    (mkIf tokenCheck {
      age.secrets."${tokenSecret}".file = _ (secretsPath + "/${tokenSecret}.age");

      services.ccdash = {
        enable = _ true;
        hub.url = _ cfg.hub.url;
        hub.tokenFile = _ config.age.secrets."${tokenSecret}".path;
        sync.enable = _ cfg.sync.enable;
        settings.attachments.enable = _ cfg.attachments.enable;
        claudeCode.attachments.enable = _ cfg.attachments.enable;
        transcribe = {
          enable = _ cfg.transcribe.enable;
          language = _ cfg.transcribe.language;
        };
        video.enable = _ cfg.video.enable;
        power = {
          suspend = _ cfg.power.suspend;
          lock = _ cfg.power.lock;
        };
        worktrees.sync = _ cfg.worktrees.sync;
        shells.enable = _ cfg.shells.enable;
        workspace = {
          enable = _ cfg.workspace.enable;
          root = _ "~/ProjectBundle";
          include = _ cfg.workspace.include;
          exclude = _ cfg.workspace.exclude;
        };
        # NOTE: ccdash assumes no terminal or editor since H14; these were its old defaults
        terminal = _ {
          command = [
            "ghostty"
            "-e"
          ];
          appId = "com.mitchellh.ghostty";
        };
        editor = _ "nvim";
        # NOTE: the meta tokens direnv injects at the workspace root (claude-code module)
        launch.env = _ [ "CLAUDE_META_*" ];
        claudeCode.channel.enable = _ cfg.channel.enable;
        claudeCode.telemetry.enable = _ cfg.telemetry.enable;
        claudeCode.statusLine = {
          enable = _ true;
          command = mkIf ccstatuslineCheck (_ (getExe claudeCodeCfg.statusline.package));
        };
      };
    })
    # |----------------------------------------------------------------------| #
    (mkIf (tokenCheck && dmsCheck) {
      services.ccdash.dms.enable = _ true;
    })
    # |----------------------------------------------------------------------| #
    (mkIf (tokenCheck && dmsCheck && niriCheck) {
      programs.niri.settings.binds =
        let
          dms =
            cmd:
            _ (
              config.lib.niri.actions.spawn (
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
          "${cfg.binds.dash}".action = dms [
            "dash"
            "toggle"
            "plugin_ccdash"
          ];
          "${cfg.binds.focusWaiting}".action = dms [
            "ccdash"
            "focusWaiting"
          ];
        };
    })
    # |----------------------------------------------------------------------| #
  ]);

  meta.maintainers = with localFlake.lib.maintainers; [ tsandrini ];
}
