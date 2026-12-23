# --- flake-parts/modules/home-manager/programs/printing-3d.nix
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
    genAttrs
    ;
  inherit (localFlake.lib.modules) mkOverrideAtHmModuleLevel;

  cfg = config.tensorfiles.hm.programs.printing-3d;
  _ = mkOverrideAtHmModuleLevel;
in
{
  options.tensorfiles.hm.programs.printing-3d = {
    enable = mkEnableOption ''
      Installs the 3D printing toolset: slicers, CAD programs and a model
      viewer (with thumbnails for file managers), and opens model files in
      Bambu Studio by default.
    '';

    bambu.enable =
      mkEnableOption ''
        Bambu Studio, the vendor slicer for Bambu Lab printers. It is unfree, so
        cache.nixos.org has no build of it and every version bump compiles it
        locally. Without it OrcaSlicer opens the model files.
      ''
      // {
        default = true;
      };
  };

  config = mkIf cfg.enable (mkMerge [
    # |----------------------------------------------------------------------| #
    {
      home.packages = [
        # --- slicers ---
        pkgs.orca-slicer # G-code generator for 3D printers (Bambu, Prusa, Voron, VzBot, RatRig, Creality, etc.)

        # --- modelling ---
        # NOTE: the 2021.01 release lacks the Manifold backend, renders take minutes
        pkgs.openscad-unstable # 3D parametric model compiler
        pkgs.freecad # General purpose Open Source 3D CAD/MCAD/CAx/CAE/PLM modeler

        # --- viewing ---
        pkgs.f3d # Fast and minimalist 3D viewer using VTK
      ];
    }
    # |----------------------------------------------------------------------| #
    (mkIf cfg.bambu.enable {
      home.packages = [
        pkgs.bambu-studio # PC Software for BambuLab's 3D printers
      ];
    })
    # |----------------------------------------------------------------------| #
    {
      xdg.mimeApps.defaultApplications =
        genAttrs
          [
            "model/stl"
            "model/3mf"
            "application/vnd.ms-3mfdocument"
          ]
          (
            _mime:
            _ [
              (if cfg.bambu.enable then "BambuStudio.desktop" else "com.orcaslicer.OrcaSlicer.desktop")
            ]
          );
    }
    # |----------------------------------------------------------------------| #
  ]);

  meta.maintainers = with localFlake.lib.maintainers; [ tsandrini ];
}
