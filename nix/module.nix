# Home Manager module for parrock.
#
# Usage, in a home-manager config:
#
#   imports = [ /path/to/parrock/nix/module.nix ];
#   programs.parrock.enable = true;
#
{ config, lib, pkgs, ... }:
let
  cfg = config.programs.parrock;
in
{
  options.programs.parrock = {
    enable = lib.mkEnableOption "parrock, an ephemeral Podman sandbox for coding agents";

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.callPackage ./package.nix { };
      description = "The parrock package to install.";
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ cfg.package ];
  };
}
