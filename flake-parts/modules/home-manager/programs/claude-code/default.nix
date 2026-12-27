# --- flake-parts/modules/home-manager/programs/claude-code/default.nix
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
  pkgs,
  system,
  ...
}:
let
  inherit (builtins) pathExists;
  inherit (lib)
    mkIf
    mkMerge
    mkEnableOption
    mkOption
    literalExpression
    mapAttrs
    mapAttrsToList
    types
    getExe
    ;
  inherit (localFlake.lib.modules) mkOverrideAtHmModuleLevel isModuleLoadedAndEnabled;

  cfg = config.tensorfiles.hm.programs.claude-code;
  _ = mkOverrideAtHmModuleLevel;

  llmPkgs = inputs.llm-agents.packages.${system};

  # NOTE: upstream recipe copies only dist/ccstatusline.js, 2.2.32 ships chunks
  ccstatusline = llmPkgs.ccstatusline.overrideAttrs {
    installPhase = ''
      runHook preInstall
      mkdir -p $out/bin $out/lib/ccstatusline
      cp -r $src/dist/. $out/lib/ccstatusline/
      substituteInPlace $out/lib/ccstatusline/ccstatusline.js \
        --replace-fail "#!/usr/bin/env node" "#!${getExe pkgs.nodejs}"
      chmod +x $out/lib/ccstatusline/ccstatusline.js
      ln -s $out/lib/ccstatusline/ccstatusline.js $out/bin/ccstatusline
      runHook postInstall
    '';
  };

  secretsCheck =
    (isModuleLoadedAndEnabled config "tensorfiles.hm.security.agenix") && cfg.secrets.enable;

  mikrotikCheck =
    (isModuleLoadedAndEnabled config "tensorfiles.hm.programs.ssh") && cfg.mikrotikLookup.enable;
in
{
  options.tensorfiles.hm.programs.claude-code = {
    enable = mkEnableOption ''
      Claude Code (Anthropic's CLI coding agent) with a declaratively
      managed global harness config — `~/.claude/CLAUDE.md` and
      `~/.claude/settings.json` — shared across hosts. MCP servers are
      inherited from `programs.mcp.servers` (mcp-servers-nix).
    '';

    secrets = {
      enable =
        mkEnableOption ''
          the per-workspace envfile secrets carrying read-only
          `CLAUDE_META_*` tokens, injected on every direnv evaluation via
          a direnvrc hook that resolves the nearest `.claude/meta-env`
          marker. Executed only when the `tensorfiles.hm.security.agenix`
          backend is loaded & enabled — a different secrets backend can
          supply the hook's envfiles instead.
        ''
        // {
          default = true;
        };

      envfileSecretsPaths = mkOption {
        type = types.attrsOf types.str;
        default = {
          meteopress = "common/claude-code-meteopress-meta-envfile";
          pesekmudra = "common/claude-code-pesekmudra-meta-envfile";
          tsandrini = "common/claude-code-tsandrini-meta-envfile";
        };
        description = ''
          Workspace name → secret path, relative to the secrets dir and
          without the `.age` suffix. Each workspace root's
          `.claude/meta-env` marker names its secret; the direnvrc hook
          resolves and loads the decrypted envfile.
        '';
      };
    };

    extraPackages.enable =
      mkEnableOption ''
        companion Claude Code ecosystem CLIs (cc-switcher, ccusage,
        claudebox, sandbox-runtime, claude-plugins,
        auto-claude, agent-browser)
      ''
      // {
        default = true;
      };

    statusline = {
      enable =
        mkEnableOption ''
          ccstatusline — customizable statusline formatter for Claude Code
        ''
        // {
          default = true;
        };

      package = mkOption {
        type = types.package;
        default = ccstatusline;
        defaultText = literalExpression "llm-agents ccstatusline with the dist/ install fix";
        readOnly = true;
        description = ''
          The ccstatusline build this module deploys, exposed for wrappers
          such as `tensorfiles.hm.services.ccdash`.
        '';
      };

      settingsFile = mkOption {
        type = types.nullOr types.path;
        default = ./config/ccstatusline.json;
        defaultText = literalExpression "./config/ccstatusline.json";
        description = ''
          Captured ccstatusline configuration deployed declaratively to
          `~/.config/ccstatusline/settings.json`. The default is the layout
          designed on flatbundle (3 powerline lines: model/effort/context,
          git + cwd, usage/cost/clock + tokens). Set to null to go back to an
          imperative file — design it with the `ccstatusline` TUI, then
          capture the resulting file here (the TUI can no longer save once
          the file is a store symlink).
        '';
      };
    };

    mikrotikLookup = {
      enable = mkEnableOption ''
        SSH client aliases for read-only MikroTik/RouterOS lookups, backing
        the `mikrotik-lookup` skill. Declares only the client side — the
        router must already carry a restricted user whose group omits
        `write`, `policy`, `sensitive`, `reboot` and `sniff`, so read-only
        is enforced by RouterOS itself rather than by agent conventions
        (a write attempt fails with `not enough permissions (9)`, and
        WireGuard private keys stay masked in every export).

        Requires `tensorfiles.hm.programs.ssh`, which owns `programs.ssh`
      '';

      user = mkOption {
        type = types.str;
        default = "claude-ro";
        description = ''
          RouterOS username to log in as, shared by every host in
          `hosts`. Must match the restricted user created on the device.
        '';
      };

      identityFile = mkOption {
        type = types.str;
        default = "~/.ssh/mikrotik_claude_ro";
        description = ''
          Private key offered to every host in `hosts`, deliberately
          separate from the primary identity. Paired with
          `IdentitiesOnly`, so keychain-loaded keys are never offered to
          the router.
        '';
      };

      hosts = mkOption {
        type = types.attrsOf (
          types.coercedTo types.str (address: { inherit address; }) (
            types.submodule {
              options = {
                address = mkOption {
                  type = types.str;
                  description = "Router address (IP or hostname).";
                };
                port = mkOption {
                  type = types.port;
                  default = 22;
                  description = "Port of the router's SSH service.";
                };
              };
            }
          )
        );
        default = {
          mikrobundle-ro = "10.10.0.1";
          pesekmudra-ro = {
            address = "10.0.0.1";
            port = 22022;
          };
        };
        example = {
          mikrobundle-ro = "10.10.0.1";
          otherrouter-ro = {
            address = "192.168.88.1";
            port = 22022;
          };
        };
        description = ''
          SSH host alias → router endpoint; a bare string is shorthand
          for `{ address = <str>; }` on port 22. The `-ro` suffix is
          load-bearing: it is what permission allow-rules match on,
          keeping a future read-write alias from being covered by the
          same prefix.

          Reachable only from where each router's service ACL allows —
          LAN/ULA for mikrobundle, the site WireGuard tunnel for
          pesekmudra.
        '';
      };
    };

    homeAssistant = {
      enable = mkEnableOption ''
        Claude's two doors into a Home Assistant instance, backing the
        `home-assistant-admin` skill: the `mcp_server` integration as the
        `home-assistant` MCP server (Streamable HTTP; OAuth 2.0 with PKCE,
        logged in once per host with `claude mcp login`), limited to the
        entities exposed to Assist, and `hass-cli`. The administration
        token is not managed here: it comes from the workspace's meta
        envfile (`CLAUDE_META_HA_TOKEN`, see `secrets`).

        Requires `programs.mcp.enable`, which the hosts set
      '';

      url = mkOption {
        type = types.str;
        default = "https://ha.home.tsandrini.sh";
        description = ''
          Base URL of the Home Assistant instance, without a trailing
          slash; the MCP endpoint is `<url>/api/mcp`.
        '';
      };
    };

    bundledHarness.enable = mkOption {
      type = types.bool;
      default = !isModuleLoadedAndEnabled config "tensorfiles.hm.services.ccdash";
      defaultText = literalExpression "!config.tensorfiles.hm.services.ccdash.enable";
      description = ''
        Whether the instructions and skills bundled in `config/`
        (`CLAUDE.md`, `rules/`, `skills/`) are written to `~/.claude`.

        Off on a machine that runs ccdash: there they come from its hub
        (Harness in the panel), whose collector never writes over a file
        that is already in place.
      '';
    };

    mutableContextPath = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = ''
        Absolute path to `CLAUDE.md` inside a live checkout of this repo.
        When set, `~/.claude/CLAUDE.md` becomes an out-of-store symlink,
        so edits apply immediately without a rebuild. When null, the
        bundled `config/CLAUDE.md` is served from the nix store instead
        (edits then require a rebuild), if `bundledHarness.enable` is set.
      '';
    };
  };

  config = mkIf cfg.enable (mkMerge [
    # |----------------------------------------------------------------------| #
    {
      programs.claude-code = {
        enable = _ true;
        package = _ llmPkgs.claude-code;
        enableMcpIntegration = _ true;

        context = mkIf (cfg.bundledHarness.enable && cfg.mutableContextPath == null) (_ ./config/CLAUDE.md);

        rules = mkIf cfg.bundledHarness.enable {
          harness-conventions = _ ./config/rules/harness-conventions.md;
        };

        skills = mkIf cfg.bundledHarness.enable (_ ./config/skills);

        settings = {
          env = {
            ANTHROPIC_AUTH_TOKEN = _ "";
            ANTHROPIC_BASE_URL = _ "";
            # NOTE: `claudeInChromeDefaultEnabled` lives in the mutable
            # ~/.claude.json, not settings.json; this triBool env outranks it
            CLAUDE_CODE_ENABLE_CFC = _ "0";
            # NOTE: memory lives in the ccdash hub (knowledge tools), never in files
            CLAUDE_CODE_DISABLE_AUTO_MEMORY = _ "1";
            # MAX_THINKING_TOKENS = _ "10000";
            # CLAUDE_AUTOCOMPACT_PCT_OVERRIDE = _ "75";
            # CLAUDE_CODE_SUBAGENT_MODEL = _ "sonnet";
          };

          model = _ "claude-opus-5-6";
          # NOTE: top-level `effortLevel` is legacy and ignored for models newer
          # than claude-opus-5; per-model keys are also what `/effort` writes
          modelSettings."claude-opus-5-6".effortLevel = _ "xhigh";
          promptSuggestionEnabled = _ false;
          awaySummaryEnabled = _ false;
          # NOTE: not on the docs page; key from the 2.1.296 settings schema
          idleCompaction = _ false;
          tui = _ "fullscreen";
          skipDangerousModePermissionPrompt = _ true;
          remoteControlAtStartup = _ false;
          skipAutoPermissionPrompt = _ true;
          # NOTE: false = "Ask each time", true = "Switch automatically"
          switchModelsOnFlag = _ false;
          enableArtifact = _ false;
          inputNeededNotifEnabled = _ true;

          # NOTE: transcript/session-data retention (default 30d)
          cleanupPeriodDays = _ 365;

          # NOTE: worktrees start from the local HEAD (unpushed commits and
          # feature branches included), not from origin's default branch
          worktree.baseRef = _ "head";

          # NOTE: git tiers of CLAUDE.md, usual command forms only. No allow
          # list: ccdash adds to it at default priority, which drops one here
          permissions.deny = _ [
            # commits, under any name
            "Bash(git commit:*)"
            "Bash(git commit-tree:*)"
            "Bash(git rebase:*)"
            "Bash(git cherry-pick:*)"
            "Bash(git revert:*)"
            "Bash(git am:*)"
            "Bash(git tag:*)"
            "Bash(git filter-branch:*)"
            "Bash(git filter-repo:*)"
            "Bash(git push:*)"
            # NOTE: an option before the subcommand passes the rules above;
            # this also refuses `git -C <dir> stash push`: run it from inside
            "Bash(git -C * commit*)"
            "Bash(git -c * commit*)"
            "Bash(git --git-dir* commit*)"
            "Bash(git -C * push*)"
            "Bash(git -c * push*)"
            "Bash(git --git-dir* push*)"
            "Bash(git -C * tag*)"
            # config and remotes; a positional `git config <key> <value>`
            # cannot be told from a read and is left to CLAUDE.md
            "Bash(git config set:*)"
            "Bash(git config unset:*)"
            "Bash(git config edit:*)"
            "Bash(git config rename-section:*)"
            "Bash(git config remove-section:*)"
            "Bash(git config* --add*)"
            "Bash(git config* --unset*)"
            "Bash(git config* --replace-all*)"
            "Bash(git config* --edit*)"
            "Bash(git remote add:*)"
            "Bash(git remote set-url:*)"
            "Bash(git remote remove:*)"
            "Bash(git remote rm:*)"
            "Bash(git remote rename:*)"
            # forge writes
            "Bash(gh pr create:*)"
            "Bash(gh pr merge:*)"
            "Bash(gh pr close:*)"
            "Bash(gh pr reopen:*)"
            "Bash(gh pr comment:*)"
            "Bash(gh pr review:*)"
            "Bash(gh pr edit:*)"
            "Bash(gh pr ready:*)"
            "Bash(gh issue create:*)"
            "Bash(gh issue close:*)"
            "Bash(gh issue reopen:*)"
            "Bash(gh issue comment:*)"
            "Bash(gh issue edit:*)"
            "Bash(gh issue delete:*)"
            "Bash(gh release create:*)"
            "Bash(gh release edit:*)"
            "Bash(gh release delete:*)"
            "Bash(gh release upload:*)"
            "Bash(gh repo create:*)"
            "Bash(gh repo delete:*)"
            "Bash(gh repo edit:*)"
            "Bash(gh repo rename:*)"
            "Bash(gh repo archive:*)"
            "Bash(gh repo fork:*)"
            "Bash(gh repo sync:*)"
            "Bash(gh workflow run:*)"
            "Bash(gh run rerun:*)"
            "Bash(gh run cancel:*)"
            "Bash(gh secret set:*)"
            "Bash(gh secret delete:*)"
            "Bash(gh variable set:*)"
            "Bash(gh variable delete:*)"
            "Bash(gh auth token:*)"
            "Bash(gh auth login:*)"
            "Bash(gh auth logout:*)"
            "Bash(gh auth refresh:*)"
            "Bash(gh auth setup-git:*)"
            # NOTE: `gh api` writes when it is given a method or a field
            "Bash(gh api* -X*)"
            "Bash(gh api* --method*)"
            "Bash(gh api* -f*)"
            "Bash(gh api* -F*)"
            "Bash(gh api* --field*)"
            "Bash(gh api* --raw-field*)"
            "Bash(gh api* --input*)"
            # NOTE: secret hygiene — env files & decrypted agenix paths never
            # enter context (`.envrc` deliberately NOT matched)
            "Read(**/.env)"
            "Read(**/.env.*)"
            "Read(/run/agenix/**)"
            "Read(/run/user/*/agenix/**)"
          ];

          # NOTE: asked in every mode, auto included; an ask rule wins over
          # any allow rule that also matches
          permissions.ask = _ [
            # no commit may come out of these: fast-forward or `--no-commit`
            "Bash(git merge:*)"
            "Bash(git pull:*)"
            # sessions never commit, so uncommitted work is the only copy
            "Bash(git reset:*)"
            "Bash(git restore:*)"
            "Bash(git checkout:*)"
            "Bash(git clean:*)"
            "Bash(git stash pop:*)"
            "Bash(git stash drop:*)"
            "Bash(git stash clear:*)"
            "Bash(git branch* -D*)"
            "Bash(git branch* -M*)"
            "Bash(git branch* -C*)"
            "Bash(git branch* -f*)"
            "Bash(git branch* --force*)"
            "Bash(git switch* -C*)"
            "Bash(git switch* -f*)"
            "Bash(git switch* --force*)"
            "Bash(git switch* --discard-changes*)"
            "Bash(git worktree remove* -f*)"
            "Bash(git worktree remove* --force*)"
            "Bash(git update-ref:*)"
            "Bash(git reflog expire:*)"
            "Bash(git reflog delete:*)"
            "Bash(git prune:*)"
          ];
        };
      };

      # NOTE: upstream `context` sends non-`isPath` values to home.file
      # `.text`; mkOutOfStoreSymlink yields a derivation -> wire `.source`
      home.file.".claude/CLAUDE.md" = mkIf (cfg.mutableContextPath != null) {
        source = config.lib.file.mkOutOfStoreSymlink cfg.mutableContextPath;
      };

    }
    # |----------------------------------------------------------------------| #
    (mkIf config.programs.git.enable {
      # NOTE: session worktrees + the line Claude Code adds itself; `force`
      # as the file exists unmanaged wherever Claude Code already ran
      programs.git.ignores = _ [
        "**/.claude/worktrees/"
        "**/.claude/settings.local.json"
      ];
      xdg.configFile."git/ignore".force = _ true;
    })
    # |----------------------------------------------------------------------| #
    (mkIf cfg.extraPackages.enable {
      home.packages = [
        localFlake.packages.${system}.cc-switcher
        llmPkgs.aperant
        llmPkgs.claudebox
        llmPkgs.sandbox-runtime
        llmPkgs.ccusage
        llmPkgs.agent-browser
      ];
    })
    # |----------------------------------------------------------------------| #
    (mkIf secretsCheck {
      # NOTE: declarations activate once the .age files exist (`agenix -e`);
      # decrypted under $XDG_RUNTIME_DIR/agenix/
      age.secrets = mkMerge (
        mapAttrsToList (
          _ws: secretPath:
          mkIf (pathExists (secretsPath + "/${secretPath}.age")) {
            "${secretPath}".file = _ (secretsPath + "/${secretPath}.age");
          }
        ) cfg.secrets.envfileSecretsPaths
      );

      # NOTE: direnv layers don't nest — nested `direnv exec` would drop a
      # workspace-root env layer. This hook runs before EVERY .envrc
      # evaluation: it walks up to the nearest `.claude/meta-env` marker
      # (identity, versioned in the meta-root) and dotenv-loads the named
      # envfile (resolution, backend-specific to agenix here).
      programs.direnv.stdlib = ''
        _claude_meta_env_load() {
          local dir="$PWD" secret_name envfile
          while [ -n "$dir" ]; do
            if [ -r "$dir/.claude/meta-env" ]; then
              secret_name="$(<"$dir/.claude/meta-env")"
              envfile="''${XDG_RUNTIME_DIR:-/run/user/$UID}/agenix/$secret_name"
              if [ -n "$secret_name" ] && [ -r "$envfile" ]; then
                dotenv "$envfile"
              fi
              break
            fi
            dir="''${dir%/*}"
          done
        }
        _claude_meta_env_load
      '';
    })
    # |----------------------------------------------------------------------| #
    (mkIf mikrotikCheck {
      programs.ssh.settings = mapAttrs (_alias: host: {
        HostName = _ host.address;
        Port = _ host.port;
        User = _ cfg.mikrotikLookup.user;
        IdentityFile = _ cfg.mikrotikLookup.identityFile;
        IdentitiesOnly = _ true;
        RequestTTY = _ "no";
      }) cfg.mikrotikLookup.hosts;
    })
    # |----------------------------------------------------------------------| #
    (mkIf cfg.homeAssistant.enable {
      warnings = lib.optional (!config.programs.mcp.enable) ''
        tensorfiles.hm.programs.claude-code.homeAssistant: programs.mcp.enable
        is off, so Claude Code gets no home-assistant MCP server.
      '';

      programs.mcp.servers.home-assistant.url = _ "${cfg.homeAssistant.url}/api/mcp";

      home.packages = [ pkgs.home-assistant-cli ];
    })
    # |----------------------------------------------------------------------| #
    (mkIf cfg.statusline.enable {
      programs.claude-code.settings.statusLine = {
        type = _ "command";
        command = _ (getExe ccstatusline);
        padding = _ 0;
      };

      # NOTE: ccstatusline doubles as its own TUI configurator
      home.packages = [ ccstatusline ];

      xdg.configFile."ccstatusline/settings.json" = mkIf (cfg.statusline.settingsFile != null) {
        source = cfg.statusline.settingsFile;
      };
    })
    # |----------------------------------------------------------------------| #
  ]);

  meta.maintainers = with localFlake.lib.maintainers; [ tsandrini ];
}
