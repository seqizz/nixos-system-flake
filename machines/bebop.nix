# Dell XPS 9310 2-in-1
{
  config,
  pkgs,
  modulesPath,
  lib,
  ...
}:
let
  secrets = import ../config/nixos/secrets.nix;
in
{
  imports = [
    (modulesPath + "/installer/scan/not-detected.nix")
    ../config/nixos/laptop/common.nix
  ];

  # (needed for flakes)
  nixpkgs.hostPlatform = "x86_64-linux";

  networking = {
    hostName = "bebop";
    networkmanager = {
      plugins = with pkgs; [
        networkmanager-openvpn
      ];
    };
  };

  system.stateVersion = "20.09";

  virtualisation.incus.preseed.profiles = [
    {
      description = "My Incus profile";
      devices = {
        eth0 = {
          "name" = "eth0";
          "nictype" = "bridged";
          "parent" = "incusbr0";
          "type" = "nic";
        };
        host-mount = {
          "path" = "/root/shared";
          "source" = "/devel/containers/%n";
          "type" = "disk";
        };
        root = {
          "path" = "/";
          "pool" = "default";
          "type" = "disk";
        };
      };
      name = "default";
    }
  ];

  # Only temporarily a work laptop, so the work environment lives in a
  # specialisation instead of the base system. See config/nixos/work-profile.nix
  # and `sysman work on|off` for the runtime switch.
  local.profiles.work.asSpecialisation = true;

  boot = {
    loader = {
      systemd-boot = {
        enable = true;
        consoleMode = "0";
        configurationLimit = 8;
      };
      efi.canTouchEfiVariables = true;
    };
    initrd = {
      systemd.enable = true;
      availableKernelModules = [
        "ahci"
        "battery"
        "i915"
        "nvme"
        "rtsx_pci_sdmmc"
        "sd_mod"
        "usb_storage"
        "xhci_pci"
      ];
      luks.devices = {
        root = {
          preLVM = true;
          device = "/dev/nvme0n1p2";
          allowDiscards = true;
        };
      };
    };
    kernelModules = [
      "kvm-intel"
      "i915"
    ];
    # kernelPackages = pkgs.linuxPackages_6_18;
    kernelPackages = pkgs.linuxPackages_latest;
    kernelParams = [
      # prevent the kernel from blanking plymouth out of the fb
      "fbcon=nodefer"
      # disable boot logo if any
      "logo.nologo"
      # tell the kernel to not be verbose
      "quiet"
      # disable systemd status messages
      "rd.systemd.show_status=auto"
      # lower the udev log level to show only errors or worse
      "rd.udev.log_level=3"
      "intel_pstate=passive"
      "i915.enable_psr=0"
    ];
  };

  services.tlp.settings = {
    "MAX_LOST_WORK_SECS_ON_BAT" = 15;
    "WOL_DISABLE" = "Y";
    # CPU
    "CPU_SCALING_GOVERNOR_ON_AC" = "performance";
    "CPU_SCALING_GOVERNOR_ON_BAT" = "schedutil";
    "CPU_ENERGY_PERF_POLICY_ON_AC" = "performance";
    "CPU_ENERGY_PERF_POLICY_ON_BAT" = "balance_power";
    "CPU_MIN_PERF_ON_AC" = 0;
    "CPU_MAX_PERF_ON_AC" = 100;
    "CPU_MIN_PERF_ON_BAT" = 0;
    "CPU_MAX_PERF_ON_BAT" = 70;
    # GPU
    "INTEL_GPU_MIN_FREQ_ON_AC" = 100;
    "INTEL_GPU_MIN_FREQ_ON_BAT" = 100;
    "INTEL_GPU_MAX_FREQ_ON_AC" = 1200;
    "INTEL_GPU_MAX_FREQ_ON_BAT" = 800;
    "INTEL_GPU_BOOST_FREQ_ON_AC" = 1300;
    "INTEL_GPU_BOOST_FREQ_ON_BAT" = 1000;
    # Battery Care
    "START_CHARGE_THRESH_BAT0" = 75;
    "STOP_CHARGE_THRESH_BAT0" = 80;
  };

  fileSystems = {
    "/" = {
      device = "/dev/disk/by-uuid/5474a12e-4fcb-44cb-9107-e7f333392836";
      fsType = "btrfs";
      options = [
        "noatime"
        "nodiratime"
        "discard=async"
        "space_cache=v2"
      ];
    };

    "/boot" = {
      device = "/dev/disk/by-uuid/B74E-E1F3";
      fsType = "vfat";
      options = [
        "nofail"
      ];
    };
  };

  powerManagement = {
    cpuFreqGovernor = lib.mkDefault "powersave";
    # Disable hid driver (gyro/accel) while sleeping
    powerDownCommands = ''
      ${pkgs.kmod}/bin/modprobe -r intel_hid
    '';
    resumeCommands = ''
      ${pkgs.kmod}/bin/modprobe intel_hid
    '';
  };

  zramSwap = {
    enable = true;
    memoryPercent = 20;
    swapDevices = 1;
  };

  hardware = {
    sensor.iio.enable = true; # For rotation sensor
  };
}
