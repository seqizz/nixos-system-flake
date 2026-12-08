{
  config,
  lib,
  pkgs,
  ...
}:
{
  imports = [
    ./helper-modules/usb-wakeup-disable.nix
    ./helper-modules/v4l2loopback.nix
  ];

  hardware = {
    bluetooth = {
      enable = true;
      settings = {
        General = {
          # Xbox controllers re-pair without a PIN after they were bonded to
          # another host, bluez rejects that unless told to accept it
          JustWorksRepairing = "always";
          FastConnectable = true;
        };
        # Xbox controllers on BLE firmware drop the link when the host
        # negotiates the slow default connection interval
        LE = {
          MinConnectionInterval = 7;
          MaxConnectionInterval = 9;
          ConnectionLatency = 0;
        };
      };
    };
    v4l2loopback.enable = true;
    logitech.wireless.enable = true;
    keyboard.qmk.enable = true;
    i2c.enable = true;
    xone.enable = true;
    xpadneo.enable = true;
    enableRedistributableFirmware = true;
    # Both laptops are Intel; nothing else enables microcode loading for them
    cpu.intel.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;

    graphics = {
      enable = true;
      enable32Bit = true;
      extraPackages = with pkgs; [
        intel-vaapi-driver
        libva-vdpau-driver
        libvdpau-va-gl
        intel-media-driver
        vulkan-loader
        libva
      ];
      extraPackages32 = with pkgs.pkgsi686Linux; [
        intel-vaapi-driver
        libva-vdpau-driver
        libvdpau-va-gl
        intel-media-driver
        vulkan-loader
        libva
      ];
    };

    usb.wakeupDisabled = [
      {
        # Logitech G413 gaming keyboard
        vendor = "046d";
        product = "c33a";
      }
      {
        # Damn fingerprint device
        vendor = "27c6";
        product = "633c";
      }
      {
        # Extra sensitive touchpad
        vendor = "2c2f";
        product = "002b";
      }
      {
        # Logitech unifying receiver (mouse)
        vendor = "046d";
        product = "c52b";
      }
      {
        # Logitech unifying receiver (kb/mouse combo)
        vendor = "046d";
        product = "c534";
      }
      {
        # ZSA Moonlander
        vendor = "3297";
        product = "1969";
      }
      {
        # Keychron V3
        vendor = "3434";
        product = "0333";
      }
    ];
  };
}
