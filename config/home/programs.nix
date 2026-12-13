{
  config,
  pkgs,
  ...
}:
let
  secrets = import ./secrets.nix { pkgs = pkgs; };
  gitConfigInnoPath = (pkgs.writeText "git-config-inno" secrets.gitConfigInno).outPath;
in
{
  programs = {
    git = {
      # enable/lfs.enable/package also set in nixos/packages.nix programs.git — needed
      # there too since shredder runs no Home Manager and still needs git installed
      enable = true;
      lfs.enable = true;
      package = pkgs.unstable.git;
      settings.user = {
        email = secrets.gitUserEmail;
        name = secrets.gitUserName;
      };
      # XXX: Unsafe before 2.53
      # settings.blame = {
      # ignoreRevsFile = ":(optional).git-blame-ignore-revs";
      # };
      includes = [
        # Work identity for every repository whose remote is the company
        # GitLab, wherever it is checked out; linked worktrees share the
        # remotes of their repository. One condition per URL form.
        {
          condition = "hasconfig:remote.*.url:git@${secrets.ghorgGitlabHost}:*/**";
          path = gitConfigInnoPath;
        }
        {
          condition = "hasconfig:remote.*.url:ssh://git@${secrets.ghorgGitlabHost}/**";
          path = gitConfigInnoPath;
        }
        {
          condition = "hasconfig:remote.*.url:https://${secrets.ghorgGitlabHost}/**";
          path = gitConfigInnoPath;
        }
        {
          path = "/home/gurkan/.config/delta-theme.gitconfig";
        }
      ];
    };

    delta = {
      enable = true;
      enableGitIntegration = true;
      options = {
        dark = "true";
        true-color = "always";
        features = "mytheme";
      };
    };

    browserpass = {
      enable = true;
      browsers = [ "firefox" ];
    };

    # WhatsApp PWA
    zapzap.enable = true;

    firefox = {
      enable = true;
      # Pin the legacy profile location. Default flips to the XDG path at
      # stateVersion 26.05; keep the existing ~/.mozilla/firefox to avoid
      # moving the profile dir.
      configPath = ".mozilla/firefox";
      # Bridges for browserpass / vdhcoapp / tridactyl. These are native
      # messaging hosts, not the browser extensions themselves.
      nativeMessagingHosts = with pkgs; [
        browserpass
        # nur.repos.wolfangaukang.vdhcoapp # stale git rev upstream, breaks eval
        tridactyl-native
      ];
      profiles.gurkan = {
        # Reuse the existing profile dir so history/logins/extensions survive.
        path = "gurkan.default";
        isDefault = true;
        # Keep the curated user.js verbatim (comments preserved) instead of
        # converting every pref into a settings attr.
        extraConfig = builtins.readFile ./config_files/firefox/user.js;
        userChrome = builtins.readFile ./config_files/firefox/userChrome.css;
        # Extensions left unmanaged on purpose: keep manual install/upgrade/
        # remove via the Firefox UI. TST's own style (treestyletab.css) is not
        # declarable anyway.
      };
    };

    rbw = {
      enable = true;
      settings = {
        base_url = secrets.passwordVaultBaseUrl;
        email = secrets.passwordVaultEmail;
        pinentry = pkgs.unstable.pinentry-rofi;
        lock_timeout = 64800; # 18 hours
      };
    };

    rofi = {
      enable = true;
      package = pkgs.rofi.override {
        plugins = with pkgs; [
          rofi-emoji
          rofi-calc
        ];
      };
      theme = "glue_pro_blue";
      settings = {
        font = "FiraCode Nerd Font 14";
        matching = "regex";
        max-history-size = 500;
        kb-clear-line = "Control+a";
        kb-move-front = "";
        kb-cancel = "Escape,Control+g,Control+bracketleft";
      };
    };

    zoxide = {
      enable = true;
      enableZshIntegration = true;
    };
    mpv.enable = true;
  };
}
#  vim: set ts=2 sw=2 tw=0 et :
