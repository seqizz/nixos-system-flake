# The network half of petctl: the per-link DNS policy (DHCP DNS against
# dnscrypt-proxy), its NetworkManager dispatcher hook, and the `petctl net`
# front-end. The services the policy steers are set up in dnscrypt.nix.
{ ... }:
let
  secrets = import ../secrets.nix;
in
{
  programs.petctl.net = {
    enable = true;
    homeSSID = secrets.homeSSID;
  };
}
