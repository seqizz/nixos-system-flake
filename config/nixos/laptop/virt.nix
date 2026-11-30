{
  config,
  pkgs,
  ...
}:
{
  networking.nftables.enable = true;
  networking.firewall.trustedInterfaces = [
    "incusbr*"
    "docker0"
  ];
  programs.dconf.enable = true;
  environment.systemPackages = with pkgs; [ virt-manager ];
  systemd.services.libvirtd.restartIfChanged = false;
  # incus-preseed is bound to incus.service (bindsTo + partOf), so a restart of
  # the daemon reruns the preseed regardless of the preseed unit's own flags.
  # A changed daemon is picked up on the next boot or manual restart.
  systemd.services.incus.restartIfChanged = false;
  systemd.services.incus-preseed = {
    restartIfChanged = false;
    stopIfChanged = false;
  };
}
