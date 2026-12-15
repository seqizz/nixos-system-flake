{ inputs, ... }:
let
  # Parent of the two trees, and of the clones that predate them.
  develFolder = "/devel";
in
{
  imports = [ inputs.gel-src.homeManagerModules.default ];

  # One layout for git clones and their worktrees
  programs.gel = {
    enable = true;
    settings = {
      repos = "${develFolder}/repos";
      worktrees = "${develFolder}/worktrees";
      # The system package of config/nixos/scripts.nix, so gel and the git
      # aliases agree on the default branch.
      default_branch_command = "git-default-branch";
      migrate = {
        root = develFolder;
        # The Go workspace and the directories shared into containers.
        exclude = [
          "go"
          "containers"
        ];
      };
    };
  };
}
