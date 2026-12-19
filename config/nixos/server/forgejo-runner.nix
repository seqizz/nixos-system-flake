{
  config,
  pkgs,
  ...
}:
let
  secrets = import ../secrets.nix;
  # each server has its own entry.
  runner = secrets.forgejoRunners.${config.networking.hostName};
in
{
  services.forgejo-runner.instances.${config.networking.hostName} = {
    enable = true;
    hostPackages = with pkgs; [
      git
      python3
      ruff
      coreutils
    ];
    settings = {
      # Jobs run directly on the host as the runner's DynamicUser, with
      # hostPackages as their PATH. Workflows select it with `runs-on: native`.
      runner.labels = [ "native:host" ];
      server.connections.default = {
        url = "https://git.gurkan.in";
        inherit (runner) uuid token;
      };
    };
  };
}
