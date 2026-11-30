# VM on UpCloud. Installed with nixos-anywhere; disk layout and
# boot loader target come from shredder-disko.nix.
{
  modulesPath,
  ...
}:
{
  networking.hostName = "shredder";

  imports = [
    (modulesPath + "/profiles/qemu-guest.nix")
    ./shredder-disko.nix
    ../config/nixos/server/common.nix
  ];

  # (needed for flakes)
  nixpkgs.hostPlatform = "x86_64-linux";

  boot = {
    loader.grub.configurationLimit = 10;
    kernelModules = [ "tcp_bbr" ];
    kernel.sysctl = {
      "net.ipv4.tcp_congestion_control" = "bbr";
      # Provider specific
      "net.ipv6.conf.ens5.use_tempaddr" = 0;
    };
  };

  # Small disk and it builds itself: let GC drop build-time dependencies
  # (rustc, cargo, sources) instead of pinning them for every live generation.
  nix.settings = {
    keep-outputs = false;
    keep-derivations = false;
  };

  swapDevices = [
    {
      device = "/swapfile";
      size = 2048;
    }
  ];

  system.stateVersion = "26.05";
}
