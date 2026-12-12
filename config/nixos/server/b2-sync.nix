{
  config,
  pkgs,
  ...
}:
let
  secrets = import ../secrets.nix;
  hardening = import ../helper-modules/service-hardening.nix;
  sourceDir = "/shared";

  # Content is encrypted, names and directory layout stay plain, so a single
  # file can be found and restored from the bucket browser. Both passwords
  # must be in `rclone obscure` form.
  rcloneConfig = pkgs.writeText "b2-sync-rclone.conf" ''
    [b2]
    type = b2
    account = ${secrets.vpsSync.b2KeyID}
    key = ${secrets.vpsSync.b2AppKey}

    [b2crypt]
    type = crypt
    remote = b2:${secrets.vpsSync.b2Bucket}
    filename_encryption = off
    directory_name_encryption = false
    password = ${secrets.vpsSync.b2CryptPassword}
    password2 = ${secrets.vpsSync.b2CryptSalt}
  '';

  # Same remotes as the service, for restores and inspection by hand:
  # `b2-rclone ls b2crypt:`, `b2-rclone copy b2crypt:mail /tmp/restore`
  b2-rclone = pkgs.writeShellScriptBin "b2-rclone" ''
    exec ${pkgs.rclone}/bin/rclone --config ${rcloneConfig} "$@"
  '';
in
{
  environment.systemPackages = [ b2-rclone ];

  systemd.services.b2-sync = {
    description = "Sync ${sourceDir} to Backblaze B2";
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    onFailure = [ "b2-sync-failure.service" ];
    unitConfig.RequiresMountsFor = sourceDir;
    environment.RCLONE_CACHE_DIR = "%C/b2-sync";
    serviceConfig = hardening // {
      Type = "oneshot";
      DynamicUser = true;
      CacheDirectory = "b2-sync";
      # The trees under the source directory belong to many service users, this lets
      # the unprivileged user read all of them and nothing more.
      AmbientCapabilities = [ "CAP_DAC_READ_SEARCH" ];
      CapabilityBoundingSet = [ "CAP_DAC_READ_SEARCH" ];
      Nice = 19;
      IOSchedulingClass = "idle";
      ExecStart = builtins.concatStringsSep " " [
        "${b2-rclone}/bin/b2-rclone sync ${sourceDir} b2crypt:"
        # Symlinks are stored as .rclonelink text files and come back as
        # symlinks on restore.
        "--links"
        # Databases and mailboxes are written to while they upload. Such a
        # file is uploaded as it was read, so the run does not fail on it.
        "--local-no-check-updated"
        # Upload buffers cost transfers * chunk size of memory.
        "--transfers 2"
        "--checkers 4"
        "--b2-chunk-size 16M"
        "--stats-one-line"
        "--stats 15m"
        "--log-level INFO"
      ];
    };
  };

  systemd.timers.b2-sync = {
    description = "Daily sync of ${sourceDir} to Backblaze B2";
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "daily";
      RandomizedDelaySec = "1h";
      Persistent = true;
    };
  };

  systemd.services.b2-sync-failure = {
    description = "Notify about a failed B2 sync";
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${pkgs.ntfy-sh}/bin/ntfy pub --tags=warning --priority=4 --title='B2 sync failed' --message='b2-sync failed on ${config.networking.hostName}, see journalctl -u b2-sync' ${secrets.ntfyTopic}";
    };
  };
}
