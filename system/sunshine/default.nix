{
  pkgs,
  lib,
  config,
  ...
}: {
  services.sunshine = {
    enable = true;
    autoStart = true;
    openFirewall = true;
    capSysAdmin = true;
    settings = {
      locale = "en";
      sunshine_name = "${config.networking.hostName}";
      system_tray = "disabled";
      controller = "disabled";
      keyboard = "disabled";
      mouse = "disabled";
      stream_audio = "disabled";
      output_name = "HEADLESS-1";
      capture = "wlr";
    };
    applications.apps = let
      headlessEnable = pkgs.writeShellScript "sunshine-headless-enable" ''
        set -euo pipefail
        if [ -n "''${XDG_RUNTIME_DIR:-}" ]; then
          printf 'output HEADLESS-1 enable\n' > "$XDG_RUNTIME_DIR/sway-headless.conf"
        fi
        exec ${lib.getExe' pkgs.sway "swaymsg"} output HEADLESS-1 enable
      '';
      headlessDisable = pkgs.writeShellScript "sunshine-headless-disable" ''
        set -euo pipefail
        if [ -n "''${XDG_RUNTIME_DIR:-}" ]; then
          ${pkgs.coreutils}/bin/rm -f "$XDG_RUNTIME_DIR/sway-headless.conf"
        fi
        exec ${lib.getExe' pkgs.sway "swaymsg"} output HEADLESS-1 disable
      '';
    in [
      {
        name = "Virual Desktop";
        prep-cmd = [
          {
            do = "${headlessEnable}";
            undo = "${headlessDisable}";
          }
        ];
        exclude-global-prep-cmd = "false";
        auto-detach = "true";
      }
    ];
  };
}
