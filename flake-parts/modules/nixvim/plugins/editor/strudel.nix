# --- flake-parts/modules/nixvim/plugins/editor/strudel.nix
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
{ localFlake, strudel-nvim }:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib)
    getExe
    mkIf
    mkMerge
    mkEnableOption
    mkPackageOption
    ;

  cfg = config.tensorfiles.nixvim.plugins.editor.strudel;

  # What strudel.cc completes from, and the sound maps it loads
  strudel-reference = pkgs.fetchzip {
    url = "https://registry.npmjs.org/@strudel/reference/-/reference-1.2.2.tgz";
    hash = "sha256-t788yDBVnSz983Vg+uLut2ruPe9JznNRNb+mp1GArpA=";
  };
  strudel-sounds = pkgs.fetchgit {
    url = "https://codeberg.org/uzu/strudel.git";
    rev = "b65e402426a1f95ee460d12dfd3f9b61c5793eaa";
    hash = "sha256-eqkxJ84fPNLMoMTDEuoJJmuDJNpXEcR2KqIz/YheI4U=";
    sparseCheckout = [
      "website/public"
      "packages/soundfonts"
    ];
  };
  reference-data = pkgs.runCommand "strudel-reference-data.json" { } ''
    ${getExe cfg.nodejsPackage} ${./strudel/build-data.mjs} ${strudel-reference} ${strudel-sounds} > $out
  '';

  strudel-nvim-built = pkgs.buildNpmPackage {
    pname = "strudel.nvim-src";
    version = strudel-nvim.shortRev or "unstable";
    src = strudel-nvim;

    nodejs = cfg.nodejsPackage;
    npmDeps = pkgs.importNpmLock { npmRoot = strudel-nvim; };
    inherit (pkgs.importNpmLock) npmConfigHook;
    env.PUPPETEER_SKIP_DOWNLOAD = "1";
    dontNpmBuild = true;

    # NOTE: edits get lost when neovim sends a cursor move along with them
    patches = [ ./strudel/stdin-framing.patch ];

    postPatch = ''
      substituteInPlace lua/strudel/init.lua \
        --replace-fail '"node "' '"${getExe cfg.nodejsPackage} "' \
        --replace-fail 'vim.bo.filetype = "javascript"' 'vim.bo.filetype = "strudel"'
    '';

    installPhase = ''
      runHook preInstall
      mkdir -p $out
      cp -r js lua node_modules package.json $out/
      runHook postInstall
    '';
  };
in
{
  options.tensorfiles.nixvim.plugins.editor.strudel = {
    enable = mkEnableOption ''
      strudel.nvim, live coding music with Strudel (https://strudel.cc) from
      `*.str` buffers, synced to a Chromium window that plays them.
    '';

    withKeymaps =
      mkEnableOption ''
        Enable the related included keymaps.
      ''
      // {
        default = true;
      };

    browserPackage = mkPackageOption pkgs "ungoogled-chromium" {
      extraDescription = "Has to be Chromium based.";
    };

    # NOTE: yargs 17 breaks on node >= 25.7, https://github.com/gruvw/strudel.nvim/pull/25
    nodejsPackage = mkPackageOption pkgs "nodejs_24" { };
  };

  config = mkIf cfg.enable (mkMerge [
    # |----------------------------------------------------------------------| #
    {
      extraPlugins = [
        (pkgs.vimUtils.buildVimPlugin {
          name = "strudel.nvim";
          src = strudel-nvim-built;
          doCheck = false;
        })
      ];

      # NOTE: a filetype of its own keeps the typescript servers and prettier away
      plugins.treesitter.languageRegister.javascript = [ "strudel" ];

      extraFiles = {
        "ftplugin/strudel.lua".text = ''
          vim.bo.commentstring = "// %s"
        '';
        "lua/strudel_reference/init.lua".source = ./strudel/reference.lua;
        "lua/strudel_reference/data.json".source = reference-data;
      };

      extraConfigLua = ''
        require("strudel").setup({
          browser_exec_path = "${getExe cfg.browserPackage}",
          update_on_save = true,
          -- NOTE: the maximised panel covers the code, and with it all visuals
          ui = { maximise_menu_panel = false },
        })
        require("strudel_reference").setup()
      '';
    }
    # |----------------------------------------------------------------------| #
    (mkIf cfg.withKeymaps {
      keymaps =
        map
          (
            {
              key,
              cmd,
              desc,
            }:
            {
              mode = "n";
              inherit key;
              action = "<cmd>${cmd}<cr>";
              options = {
                inherit desc;
                silent = true;
              };
            }
          )
          [
            {
              key = "<leader>ml";
              cmd = "StrudelLaunch";
              desc = "Strudel launch and sync buffer";
            }
            {
              key = "<leader>mq";
              cmd = "StrudelQuit";
              desc = "Strudel quit";
            }
            {
              key = "<leader>mt";
              cmd = "StrudelToggle";
              desc = "Strudel play/stop";
            }
            {
              key = "<leader>mu";
              cmd = "StrudelUpdate";
              desc = "Strudel update (evaluate)";
            }
            {
              key = "<leader>ms";
              cmd = "StrudelStop";
              desc = "Strudel stop";
            }
            {
              key = "<leader>mx";
              cmd = "StrudelExecute";
              desc = "Strudel switch to buffer and update";
            }
          ];
    })
    # |----------------------------------------------------------------------| #
  ]);

  meta.maintainers = with localFlake.lib.maintainers; [ tsandrini ];
}
