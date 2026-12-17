{ pkgs, ... }:
let
  secrets = import ./secrets.nix { pkgs = pkgs; };

  selfGitHost = "git.gurkan.in";

  # ghorg runs GHORG_TOKEN_CMD and takes its stdout as the token, so no token
  # has to live in conf.yaml (a store symlink, world-readable) or in the
  # environment. glab already keeps a working token in its own config, this
  # only hands it over.
  ghorg-glab-token = pkgs.writeShellApplication {
    name = "ghorg-glab-token";

    runtimeInputs = [ pkgs.glab ];

    # writeShellApplication already prepends `set -euo pipefail`.
    text = ''
      host="''${GITLAB_HOST:-${secrets.ghorgGitlabHost}}"

      # glab writes its status report to stderr even on success, which would
      # show up on every ghorg run; swallow it and report failures ourselves.
      if ! glab auth status --hostname "$host" >/dev/null 2>&1; then
        echo "ghorg-glab-token: no valid glab session for $host," \
             "run: glab auth login --hostname $host" >&2
        exit 1
      fi

      token=$(glab config get token --host "$host")

      # An unknown key makes glab exit 0 with empty output, which ghorg would
      # otherwise pass on as an empty token and fail with a confusing 401.
      if [ -z "$token" ]; then
        echo "ghorg-glab-token: glab stores no token for $host" >&2
        exit 1
      fi

      # No trailing newline: ghorg puts this straight into the PRIVATE-TOKEN
      # header.
      printf '%s' "$token"
    '';
  };

  # Token for the API of the personal git host, read from the file
  # config/home/files.nix writes from secrets.nix.
  ghorg-personal-token = pkgs.writeShellApplication {
    name = "ghorg-personal-token";

    text = ''
      file="''${XDG_CONFIG_HOME:-$HOME/.config}/ghorg/personal-token"

      if [ ! -r "$file" ]; then
        echo "ghorg-personal-token: $file is missing or unreadable," \
             "it comes from secrets.ghorgPersonalToken (${selfGitHost})" >&2
        exit 1
      fi

      # Command substitution strips the trailing newline an editor leaves.
      token=$(<"$file")

      if [ -z "$token" ]; then
        echo "ghorg-personal-token: $file is empty" >&2
        exit 1
      fi

      # No trailing newline: ghorg puts this straight into the Authorization
      # header.
      printf '%s' "$token"
    '';
  };
in
{
  home.packages = [
    pkgs.ghorg # Clone whole organizations from git remotes
    ghorg-glab-token
    ghorg-personal-token
  ];

  xdg.configFile = {
    "ghorg/conf.yaml".source = ./config_files/ghorg;
    # Selected per reclone job with `--config`, because GHORG_TOKEN_CMD and the
    # SCM type are global within one config file.
    "ghorg/personal.yaml".text = ''
      GHORG_SCM_TYPE: gitea
      GHORG_SCM_BASE_URL: https://${selfGitHost}
      GHORG_CLONE_PROTOCOL: ssh
      GHORG_NO_CLEAN: true
      GHORG_FETCH_ALL: true
      GHORG_CONCURRENCY: 8
      GHORG_COLOR: enabled
      GHORG_RECLONE_VERBOSE: true
      GHORG_PRUNE: false
      GHORG_TOKEN_CMD: ghorg-personal-token
    '';
    "ghorg/reclone.yaml".text = secrets.ghorgReclone;
  };
}
#  vim: set ts=2 sw=2 tw=0 et :
