{
  config,
  lib,
  pkgs,
  ...
}:
{
  services = {
    acpid.enable = true;
    fwupd.enable = true;
    gnome = {
      gnome-keyring.enable = true;
      gcr-ssh-agent.enable = false; # disable gnome ssh agent (conflicts)
    };
    greenclip = {
      enable = true; # clipboard daemon
      # @Reference to unmark a broken haskell package, wth..
      # package = (with pkgs.haskell.lib; markUnbroken (addExtraLibrary pkgs.haskellPackages.greenclip pkgs.xlibs.libXScrnSaver));
      # package = pkgs.haskell.lib.overrideCabal pkgs.haskellPackages.greenclip (oa: {
      #   src = pkgs.fetchFromGitHub {
      #     owner = "erebe";
      #     repo = "greenclip";
      #     rev = "b98bb1d3487cc192a5771579d21674ca9480a9b3";
      #     sha256 = "1jkx0i3a92190chz5ddy7g0afnzjn6d87wxk0ssxmsqji79mdiyj";
      #   };
      # });
    };
    gvfs.enable = true;
    lorri.enable = true;
    udisks2.enable = true; # automount daemon

    printing.enable = true;
    # Printer discovery
    avahi = {
      enable = true;
      nssmdns4 = true;
      nssmdns6 = true;
      openFirewall = true;
    };
    samba.enable = true;

    logind.settings.Login = {
      "HandleSuspendKey" = "ignore";
      "HandlePowerKey" = "ignore";
    };

    udev = {
      extraRules = lib.mkMerge [
        # try mq-deadline as IO scheduler for NVMe
        ''ACTION=="add|change", KERNEL=="nvme[0-9]n[0-9]", ATTR{queue/scheduler}="mq-deadline"''
        # autosuspend USB devices
        ''ACTION=="add", SUBSYSTEM=="usb", TEST=="power/control", ATTR{power/control}="auto"''
        # Logitech unifying receivers stay awake, remote wakeup delays the first pointer motion
        ''ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="046d", ATTR{idProduct}=="c52b|c534", ATTR{power/control}="on"''
        # autosuspend PCI devices
        ''ACTION=="add", SUBSYSTEM=="pci", TEST=="power/control", ATTR{power/control}="auto"''
        # disable Ethernet Wake-on-LAN
        ''ACTION=="add", SUBSYSTEM=="net", NAME=="enp*", RUN+="${pkgs.ethtool}/sbin/ethtool -s $name wol d"''
        # ZSA Moonlander
        ''SUBSYSTEM=="usb", ATTR{idVendor}=="3297", ATTR{idProduct}=="1969", TAG+="uaccess", TAG+="udev-acl"''
        # VIAL
        ''KERNEL=="hidraw*", SUBSYSTEM=="hidraw", MODE="0666", ATTRS{idVendor}=="3434", GROUP="adm", TAG+="uaccess", TAG+="udev-acl"''
        # @Reference to run a script on AC connect/disconnect
        # ''SUBSYSTEM=="power_supply", ATTR{online}=="0", RUN+="${power_adjust}/bin/power_adjust disconnected"''
        # ''SUBSYSTEM=="power_supply", ATTR{online}=="1", RUN+="${power_adjust}/bin/power_adjust connected"''
      ];
    };

    tlp = {
      enable = true;
    };

    my_snapper = {
      subvolume = "/home";
    };

    my_syncthing = {
      user = "gurkan";
      group = "gurkan";
      configDir = "/home/gurkan/.config/syncthing";
      repoPath = "/home/gurkan/syncfolder";
      # Folder for syncthing's DB
      dataDir = "/home/gurkan/.local/share/syncthing";
    };
  };
  environment.systemPackages = with pkgs; [
    nssmdns
  ];

  systemd = {
    # I guess we can also do these on home-manager side too but I could not find a way
    user.services = {
      # Lorri is a daemon which can write stuff, workaround
      lorri.serviceConfig.ProtectHome = lib.mkForce false;
      updatesong.restartIfChanged = false;
    };

    services = {
      # Do not restart these, since it fucks up the current session
      systemd-logind.restartIfChanged = false;
      polkit.restartIfChanged = false;
      display-manager.restartIfChanged = false;
      NetworkManager.restartIfChanged = false;
      wpa_supplicant.restartIfChanged = false;

      lock-before-sleeping = {
        restartIfChanged = false;

        unitConfig = {
          Description = "Helper service to bind locker to sleep.target";
        };
        serviceConfig = {
          ExecStart = "${pkgs.slock}/bin/slock";
          Type = "simple";
        };
        before = [
          "sleep.target"
          "suspend.target"
        ];
        wantedBy = [
          "sleep.target"
          "suspend.target"
        ];
        environment = {
          DISPLAY = ":0";
          XAUTHORITY = "/home/gurkan/.Xauthority";
        };
      };
    };
  };

  virtualisation = {
    docker = {
      enable = true;
      enableOnBoot = false;
      # Enable clashing with my wireguard networks
      daemon.settings = {
        bip = "172.44.1.5/24";
        fixed-cidr = "172.44.1.0/25";
        default-address-pools = [
          {
            base = "172.44.0.0/16";
            size = 24;
          }
        ];
      };
    };
  };

  # iphone settings
  iphone = {
    enable = true;
    user = "gurkan";
  };

  programs = {
    # Sets setuid wrapper for slock
    slock.enable = true;
  };
}
