# --- parts/hosts/default.nix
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
  lib,
  inputs,
  withSystem,
  config,
  ...
}:
let
  inherit (inputs.flake-parts.lib) importApply;
  inherit (config.agenix) secretsPath;
  inherit (config) infraVars;

  sharedModules = [
    # TODO: this break pupibundle
    inputs.nix-topology.nixosModules.default
    # inputs.lix-module.nixosModules.default
  ];

  ## Temporary workarounds for packages broken in the pinned nixpkgs; drop
  ## each entry once its fix lands upstream.
  ##
  ## # Arguments
  ## - `prev`: the package set before this overlay.
  ##
  ## # Returns
  ## An attrset of package overrides.
  nixpkgsFixes = _final: prev: {
    # TODO: drop once nixpkgs pywal16 splits its makeWrapperArgs
    # NOTE: one-string "--prefix PATH : …" breaks under __structuredAttrs
    pywal16 = prev.pywal16.overridePythonAttrs (old: {
      makeWrapperArgs = lib.concatMap (lib.splitString " ") old.makeWrapperArgs;
    });

    # TODO: drop once sphinxHook reads sphinxBuilders as an array
    # NOTE: hook evals "$sphinxBuilders" (first element only) under __structuredAttrs
    khal = prev.khal.overridePythonAttrs (old: {
      sphinxBuilders = lib.concatStringsSep " " old.sphinxBuilders;
    });
  };

  sharedOverlays = [
    inputs.nix-topology.overlays.default
    nixpkgsFixes
  ];

  mkHost =
    args: hostName:
    {
      initFunction ? inputs.nixpkgs.lib.nixosSystem,
      extraSpecialArgs ? { },
      extraModules ? [ ],
      extraOverlays ? [ ],
      withHomeManager ? false,
      hostImportArgs ? { },
      ...
    }:
    let
      baseSpecialArgs = {
        inherit (args) system;
        inherit inputs hostName;
      }
      // extraSpecialArgs;
    in
    initFunction {
      inherit (args) system;
      specialArgs = baseSpecialArgs // {
        inherit hostName;
        host.hostName = hostName;
      };
      modules = [
        {
          nixpkgs.overlays = extraOverlays;
          nixpkgs.config.allowUnfree = true;
          networking.hostName = hostName;
        }
        (importApply ./${hostName} hostImportArgs)
      ]
      ++ extraModules
      # Disabled by default, therefore load every module and enable via attributes
      # instead of imports
      ++ (lib.attrValues config.flake.nixosModules)
      ++ (
        if withHomeManager then
          [
            inputs.home-manager.nixosModules.home-manager
            {
              home-manager = {
                useGlobalPkgs = true;
                useUserPackages = true;
                extraSpecialArgs = baseSpecialArgs;
                sharedModules = lib.attrValues config.flake.homeModules;
              };
            }
          ]
        else
          [ ]
      );
    };
in
{
  flake.nixosConfigurations = {
    flatbundle = withSystem "x86_64-linux" (
      args:
      mkHost args "flatbundle" {
        withHomeManager = true;
        extraOverlays = sharedOverlays ++ [
          inputs.emacs-overlay.overlays.default
          inputs.nur.overlays.default
          inputs.niri.overlays.niri
          # neovim-nightly-overlay.overlays.default
          # (final: _prev: { nur = import inputs.nur { pkgs = final; }; })
        ];
        extraModules = sharedModules ++ [
          inputs.nur.modules.nixos.default
        ];
        hostImportArgs = {
          inherit inputs;
        };
      }
    );
    jetbundle = withSystem "x86_64-linux" (
      args:
      mkHost args "jetbundle" {
        withHomeManager = true;
        extraOverlays = sharedOverlays ++ [
          inputs.emacs-overlay.overlays.default
          inputs.nur.overlays.default
          inputs.niri.overlays.niri
          # neovim-nightly-overlay.overlays.default
          # (final: _prev: { nur = import inputs.nur { pkgs = final; }; })
        ];
        extraModules = sharedModules ++ [
          inputs.nur.modules.nixos.default
        ];
        hostImportArgs = {
          inherit inputs;
        };
      }
    );
    pupibundle = withSystem "aarch64-linux" (
      args:
      mkHost args "pupibundle" {
        # NOTE: not nixosSystemFull: its global rpi overlay (ffmpeg, kodi, …)
        # misses the binary cache; the rpi builds stay reachable as `pkgs.rpi`
        initFunction = inputs.nixos-raspberrypi.lib.nixosSystem;
        extraOverlays = sharedOverlays;
        extraModules = [
          inputs.nixos-generators.nixosModules.all-formats
        ];
        extraSpecialArgs = {
          inherit (inputs) nixos-raspberrypi; # NOTE: required for nixos-raspberrypi
        };
        hostImportArgs = {
          inherit inputs infraVars secretsPath;
        };
      }
    );
    remotebundle = withSystem "x86_64-linux" (
      args:
      mkHost args "remotebundle" {
        extraOverlays = sharedOverlays;
        extraModules = sharedModules;
        hostImportArgs = {
          inherit
            inputs
            secretsPath
            infraVars
            ;
        };
      }
    );
    blehbundle = withSystem "x86_64-linux" (
      args:
      mkHost args "blehbundle" {
        extraOverlays = sharedOverlays;
        extraModules = sharedModules;
        hostImportArgs = {
          inherit
            inputs
            infraVars
            secretsPath
            importApply
            ;
        };
      }
    );
    navibundle = withSystem "x86_64-linux" (
      args:
      mkHost args "navibundle" {
        withHomeManager = true;
        extraOverlays = sharedOverlays ++ [
          inputs.emacs-overlay.overlays.default
          inputs.nur.overlays.default
          inputs.niri.overlays.niri
        ];
        extraModules = sharedModules ++ [
          inputs.nur.modules.nixos.default
        ];
        hostImportArgs = {
          inherit inputs infraVars;
        };
      }
    );
    krupikbundle = withSystem "x86_64-linux" (
      args:
      mkHost args "krupikbundle" {
        withHomeManager = true;
        extraOverlays = sharedOverlays ++ [
          inputs.emacs-overlay.overlays.default
          inputs.nur.overlays.default
          inputs.niri.overlays.niri
        ];
        extraModules = sharedModules ++ [
          inputs.nur.modules.nixos.default
        ];
        hostImportArgs = {
          inherit inputs infraVars secretsPath;
          # NOTE: the initrd sshd takes its authorized keys from here
          inherit (config.agenix) pubkeys;
        };
      }
    );
    spinorbundle = withSystem "x86_64-linux" (
      args:
      mkHost args "spinorbundle" {
        withHomeManager = true;
        extraOverlays = sharedOverlays ++ [
          inputs.emacs-overlay.overlays.default
          inputs.nur.overlays.default
          # neovim-nightly-overlay.overlays.default
          # (final: _prev: { nur = import inputs.nur { pkgs = final; }; })
        ];
        extraModules = sharedModules ++ [
          inputs.nur.modules.nixos.default
        ];
        hostImportArgs = {
          inherit inputs;
        };
      }
    );
  };
}
