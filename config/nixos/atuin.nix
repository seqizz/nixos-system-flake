{ ... }:
let
  secrets = import ./secrets.nix;
in
{
  programs.atuin = {
    enable = true;
    # Up/Down belong to history-substring-search, bound in the user's zshrc.
    flags = [ "--disable-up-arrow" ];
    settings = {
      sync_address = "https://${secrets.atuinSyncHost}${secrets.atuinSyncPathPrefix}";
      invert = true;
      show_help = false;
      style = "compact";
      inline_height = 25;
      theme.name = "marine";
      tmux = {
        enabled = "true";
        width = "90%";
        height = "60%";
      };
    };
  };
}
#  vim: set ts=2 sw=2 tw=0 et :
