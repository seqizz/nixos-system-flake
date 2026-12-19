{
  pkgs,
  lib,
  config,
  ...
}:
{
  imports = [
    ../common.nix

    ./acme.nix
    ./anubis.nix
    ./atuin.nix
    ./b2-sync.nix
    ./bind.nix
    ./bots/kufur-bot.nix
    ./bots/timezone-bot.nix
    ./comment-engine.nix
    ./forgejo.nix
    ./forgejo-runner.nix
    ./gotosocial.nix
    ./logrotate.nix
    ./mailserver.nix
    ./monitor.nix
    ./rustypaste.nix
    ./shadowsocks.nix
    ./ssh.nix
    ./updatesong.nix
    ./websites.nix
    ./yarr.nix
  ];

  local.profiles.server.enable = true;

  environment.systemPackages = with pkgs; [
    zoxide # Not available as an option yet, configured on home-manager separately
  ];

  boot.kernel.sysctl = {
    # I don't have time-critical stuff, but generally low on memory
    "vm.swappiness" = 50;
  };

  services.my_syncthing = {
    repoPath = "/shared/syncfolder";
  };
}
