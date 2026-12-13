{ pkgs, ... }:
let
  # git, fzf and git-default-branch come from PATH, they are system packages.
  gel-program = pkgs.writers.writePython3Bin "gel" { } (builtins.readFile ./scripts/gel.py);

  # The program plus its two zsh files. site-functions of every profile is on
  # fpath, which makes the completion visible to compinit and the function of
  # the same name available to `autoload` (see config_files/zsh_nix).
  gel = pkgs.runCommand "gel" { } ''
    mkdir -p $out/bin
    ln -s ${gel-program}/bin/gel $out/bin/gel
    install -Dm444 ${./scripts/gel.zsh} $out/share/zsh/site-functions/gel
    install -Dm444 ${./scripts/_gel} $out/share/zsh/site-functions/_gel
  '';

  # Parent of the two trees, and of the clones that predate them.
  devel = "/devel";
in
{
  home.packages = [
    gel # One layout for git clones and their worktrees
  ];

  xdg.configFile."gel/config.toml".source = (pkgs.formats.toml { }).generate "gel-config.toml" {
    repos = "${devel}/repos";
    worktrees = "${devel}/worktrees";
    migrate = {
      root = devel;
      # The Go workspace and the directories shared into containers.
      exclude = [
        "go"
        "containers"
      ];
    };
  };
}
