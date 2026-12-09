# DNS resolution strategy, in order of preference:
#
# 1. VPN routing domains
#    WireGuard/NM VPN links may provide per-link DNS + routing domains.
#    systemd-resolved should still route matching domains to VPN DNS.
#
# 2. Home wifi
#    When connected to HOME_SSID, use DHCP-provided DNS naturally
#    — expected to be pi-hole.
#
# 3. Captive portal / not-yet-full connectivity
#    On unknown/public networks, first keep/restore DHCP DNS.
#    This is required because captive portals often rely on their own DNS
#    for portal detection and login redirection.
#
# 4. Outside networks after full connectivity
#    Once NetworkManager reports FULL connectivity, override the physical
#    link DNS to localhost dnscrypt-proxy.
#
# 5. Fallback
#    If no usable per-link DNS exists, resolved has Quad9 fallback.
#
# Important tradeoff:
# - This intentionally allows a small DHCP DNS window on public networks
#   before captive portal/login/full-connectivity detection completes.
# - If you want zero DNS leak on public networks, automatic captive portal
#   support and that goal conflict; use a manual "portal mode" instead.
#
# Manual escape hatch:
#   petctl net dns dhcp [MINUTES]
#     -> DHCP DNS everywhere, dnscrypt stopped; ends by itself (default 15min)
#
#   petctl net dns dhcp --sticky
#     -> the same, until `petctl net dns auto` or a reboot
#
#   petctl net dns auto
#     -> normal policy resumes at once
#
# Notes:
# - The policy itself lives in petctl (the petctl-src flake input), whose
#   NixOS module hooks it into the NetworkManager dispatcher; petctl.nix turns
#   that on. This file sets up the services the policy steers.
#   `petctl net status` shows the live state.
# - Every resolver switch flushes resolved's cache. That cache is global rather
#   than per-link, so without the flush a name only the home pi-hole knows stays
#   NXDOMAIN for the full negative TTL after arriving home, and names blocked by
#   gravity stay unblocked after leaving.
# - NetworkManager connectivity checking must be enabled for this to work.
# - Replace the connectivity URI with your own endpoint if you dislike
#   using the GNOME one.
# - dnscrypt-proxy lifecycle is owned by petctl (not autostarted by
#   systemd). It is only started when NM reports FULL connectivity on a
#   non-home network and DHCP DNS is not forced. Captive portals would
#   otherwise poison its internal state by blocking upstream resolvers.

{
  config,
  lib,
  pkgs,
  ...
}:
{
  services.resolved = {
    enable = true;
    settings.Resolve = {
      FallbackDNS = [ "9.9.9.9" ];
      # avahi owns mDNS (nssmdns + printer/samba discovery). Two mDNS stacks
      # joining the same multicast group makes discovery unreliable, so keep
      # resolved out of it. LLMNR left on (avahi doesn't handle it).
      MulticastDNS = false;
    };
  };

  # Don't let dnscrypt-proxy module set global DNS, we manage per-link DNS.
  networking.nameservers = lib.mkForce [ ];

  # Enable NM connectivity state, needed to distinguish FULL vs PORTAL/LIMITED.
  networking.networkmanager.settings.connectivity = {
    enabled = true;
    uri = "http://nmcheck.gnome.org/check_network_status.txt";
    interval = 60;
    timeout = 5;
  };

  # petctl owns the service lifecycle (start on FULL non-home, stop otherwise).
  # Prevents the proxy from thrashing/poisoning state during captive portal phase.
  systemd.services.dnscrypt-proxy.wantedBy = lib.mkForce [ ];

  # upstreamDefaults = true (default) provides sane source list, keys, and URLs
  services.dnscrypt-proxy = {
    enable = true;
    settings = {
      listen_addresses = [
        "127.0.0.1:53"
        "[::1]:53"
      ];
      server_names = [
        "scaleway-fr"
        "quad9-dnscrypt-ip4-nofilter-pri"
        "dnscrypt.eu-dk"
      ];
      require_nolog = true;
      require_nofilter = true;
      # Use TCP to upstream resolvers. resolved fires A+AAAA in parallel; over
      # UDP the internet path occasionally drops one query, and dnscrypt then
      # sits on its (default 5000ms) timeout with no fast per-query retry, so a
      # single lost packet costs a full 5s cold lookup. TCP retransmits lost
      # segments itself, removing those stalls.
      force_tcp = true;
      cache = true;
      cache_size = 512;
      cache_min_ttl = 60;
      cache_max_ttl = 720;
    };
  };
}
