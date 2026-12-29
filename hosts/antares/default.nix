{
  inputs,
  pkgs,
  ...
}: {
  imports = [
    ./hardware-configuration.nix
    ./disko.nix

    ../../system
    ../../system/desktop.nix
    ../../system/users/c3r5b8.nix

    ../../system/bluetooth
    ../../system/steam
  ];
  home-manager = {
    extraSpecialArgs = {
      inherit inputs;
    };
    useGlobalPkgs = true;
    useUserPackages = true;
    backupFileExtension = "backup";
    users = {
      c3r5b8 = import ./home.nix;
    };
  };
  nixpkgs.overlays = [
    inputs.nur.overlays.default
  ];
  networking = {
    hostName = "antares";
  };

  hardware.graphics = {
    enable = true;
    enable32Bit = true;
  };

  hardware.i2c.enable = true;
  programs.sway.enable = true;

  services.udev.extraRules = ''
    ACTION=="add", SUBSYSTEM=="drm", KERNEL=="card[0-9]", ATTR{device/vendor}=="0x1002", ATTR{device/device}=="0x747e", TAG+="systemd", ENV{SYSTEMD_WANTS}="amdgpu-mclk-lock.service"
  '';

  systemd.services.amdgpu-mclk-lock = {
    description = "Lock AMD GPU memory clock to state 3";
    wantedBy = [
      "multi-user.target"
      "suspend.target"
      "hibernate.target"
      "hybrid-sleep.target"
      "suspend-then-hibernate.target"
    ];
    after = [
      "suspend.target"
      "hibernate.target"
      "hybrid-sleep.target"
      "suspend-then-hibernate.target"
    ];
    serviceConfig.Type = "oneshot";
    script = ''
      for dev in /sys/class/drm/card*/device; do
        [ -r "$dev/vendor" ] && [ -r "$dev/device" ] || continue
        read -r vendor < "$dev/vendor"
        read -r device < "$dev/device"
        if [ "$vendor" = "0x1002" ] && [ "$device" = "0x747e" ] \
           && [ -w "$dev/power_dpm_force_performance_level" ] \
           && [ -w "$dev/pp_dpm_mclk" ]; then
          printf 'manual\n' > "$dev/power_dpm_force_performance_level"
          printf '3\n' > "$dev/pp_dpm_mclk"
        fi
      done
    '';
  };

  nixpkgs = {
    config = {
      allowUnfree = true;
      allowUnfreePredicate = _: true;
    };
  };
  nix.settings.experimental-features = ["nix-command" "flakes"];

  system.stateVersion = "26.05";
}
