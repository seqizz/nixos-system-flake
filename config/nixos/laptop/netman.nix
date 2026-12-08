# netman: the per-link DNS policy (DHCP DNS against dnscrypt-proxy), its
# NetworkManager dispatcher hook, and the status/doctor/pause/vpn front-end.
# The logic lives in ../scripts/netman, this module only hands it tool paths
# and the home network name. The services it steers are set up in dnscrypt.nix.
{
  pkgs,
  ...
}:
let
  writeSubbedBin =
    (import ../helper-modules/writeSubbedBin.nix {
      pkgs = pkgs;
    }).writeSubbedBin;

  secrets = import ../secrets.nix;

  # Store paths throughout: the dispatcher runs netman with a minimal PATH.
  settings = {
    home_ssid = secrets.homeSSID;
    dnscrypt_unit = "dnscrypt-proxy.service";
    nmcli = "${pkgs.networkmanager}/bin/nmcli";
    resolvectl = "${pkgs.systemd}/bin/resolvectl";
    systemctl = "${pkgs.systemd}/bin/systemctl";
    systemd_run = "${pkgs.systemd}/bin/systemd-run";
    kdig = "${pkgs.knot-dns}/bin/kdig";
    wg = "${pkgs.wireguard-tools}/bin/wg";
    # The NixOS security wrapper: only the wrapper is owned by root with the
    # setuid bit, the store binary refuses to run.
    sudo = "/run/wrappers/bin/sudo";
  };

  netman = writeSubbedBin {
    name = "netman";
    src = ../scripts/netman;
    python = pkgs.python3;
    config = pkgs.writeText "netman.json" (builtins.toJSON settings);
  };
in
{
  environment.systemPackages = [
    netman
    # zsh picks completions up from share/zsh/site-functions of the system
    # profile.
    (pkgs.writeTextDir "share/zsh/site-functions/_netman" (
      builtins.readFile ../scripts/netman-completion.zsh
    ))
  ];

  # Every policy decision is taken inside netman, so the manual commands and
  # the dispatcher cannot drift apart.
  networking.networkmanager.dispatcherScripts = [
    {
      source = pkgs.writeText "netman-dispatch" ''
        #!${pkgs.bash}/bin/bash
        exec ${netman}/bin/netman dispatch "$1" "$2"
      '';
      type = "basic";
    }
  ];
}
