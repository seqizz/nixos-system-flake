{
  lib,
  config,
  ...
}:
let
  secrets = import ../secrets.nix;
  cfg = config.services.atuin;
  dataDir = "/shared/atuin";
in
{
  services.atuin = {
    enable = true;
    # Every route lives under the prefix, so it works as a shared secret that
    # a request must carry before it reaches the server at all.
    path = secrets.atuinSyncPathPrefix;
    database = {
      createLocally = false;
      uri = "sqlite://${dataDir}/atuin.db";
    };
  };

  users = {
    users.atuin = {
      isSystemUser = true;
      group = "atuin";
    };
    groups.atuin = { };
  };

  systemd = {
    tmpfiles.settings."10-atuin".${dataDir}.d = {
      user = "atuin";
      group = "atuin";
      mode = "0700";
    };
    services.atuin = {
      unitConfig.RequiresMountsFor = dataDir;
      serviceConfig = {
        # A static user gives the database directory on /shared a stable owner.
        DynamicUser = lib.mkForce false;
        User = "atuin";
        Group = "atuin";
      };
    };
  };

  services.nginx.virtualHosts.${secrets.atuinSyncHost} = {
    forceSSL = true;
    useACMEHost = secrets.atuinAcmeHost;
    extraConfig = ''
      # Request lines contain the secret prefix.
      access_log off;
      # A sync page is up to 100 records of maxHistoryLength bytes each.
      client_max_body_size 4m;
    '';
    locations = {
      ${secrets.atuinSyncPathPrefix}.proxyPass = "http://${cfg.host}:${toString cfg.port}";
      # Close the connection without an answer for anything outside the prefix.
      "/".return = "444";
    };
  };
}
#  vim: set ts=2 sw=2 tw=0 et :
