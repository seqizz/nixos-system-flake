# stutter: key chatter filter. It grabs the selected keyboards and replays
# their events through virtual uinput devices, minus presses that follow the
# release of the same key within the window. The daemon and its NixOS module
# come from the stutter-src flake input.
{ inputs, ... }:
{
  imports = [ inputs.stutter-src.nixosModules.default ];

  services.stutter = {
    enable = true;
    windowMs = 25;
    # Keychron V3, whose switches chatter. It moves between the laptops.
    devices = [ "3434:0333" ];
  };
}
