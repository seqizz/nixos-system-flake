# petctl: one command for rebuilding, the runtime work/private switch,
# generation housekeeping and generation diffs. The tool and its NixOS module
# come from the petctl-src flake input, this file only sets the facts that
# differ per machine. The network half is turned on in laptop/petctl.nix.
{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  workSpecialisation = config.local.profiles.work.asSpecialisation;

  myConfigBase = if config.local.profiles.server.enable then "/shared" else "/home/gurkan";
in
{
  imports = [ inputs.petctl-src.nixosModules.default ];

  # The jail toolbox needs no step in `petctl clean`: `llm-custody` expires
  # its leases and unpins the generations at every jail start, so whatever
  # the clean collects is already unreferenced.
  programs.petctl = {
    enable = true;
    flakePath = "${myConfigBase}/syncfolder/dotfiles/nixos-system-flake";
    inherit workSpecialisation;
    # Both belong to the profile switch, so a machine without the
    # specialisation does not pull them into its closure through here.
    awesomeClient = lib.mkIf workSpecialisation "${pkgs.awesome}/bin/awesome-client";
    skillissue = lib.mkIf workSpecialisation "${pkgs.skillissue}/bin/skillissue";
  };
}
