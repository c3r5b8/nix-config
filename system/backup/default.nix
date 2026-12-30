{
  config,
  pkgs,
  ...
}: {
  sops.secrets.rcloneConfig = {};
  sops.secrets.resticPass = {};
  services.restic.backups.persist = {
    initialize = true;
    repository = "rclone:gdrive:backup/${config.networking.hostName}";
    rcloneConfigFile = config.sops.secrets.rcloneConfig.path;
    passwordFile = config.sops.secrets.resticPass.path;
    paths = ["/persist"];
    exclude = [
      "/persist/system/var/lib/containers"
      "/persist/system/var/log"
      "/persist/system/var/lib/systemd/coredump"
      "/persist/system/var/lib/systemd/timers"
      "/persist/system/var/lib/systemd/backlight"
      "/persist/system/root/.cache"
      "/persist/c3r5b8/home/c3r5b8/.local/share/Steam"
      "/persist/c3r5b8/home/c3r5b8/.local/share/nvim"
      "/persist/c3r5b8/home/c3r5b8/downloads"
    ];
    pruneOpts = [
      "--keep-daily 7"
      "--keep-weekly 4"
      "--keep-monthly 6"
    ];
    extraBackupArgs = ["--one-file-system" "--exclude-caches"];
    timerConfig = {
      OnCalendar = "*-*-* 05:00:00";
      Persistent = true;
    };
  };
  systemd.services.restic-backups-persist.serviceConfig = let
    acPowerCheck = pkgs.writeShellScript "restic-backups-persist-ac-check" ''
      set -euo pipefail

      timeout=43200

      while ! ${pkgs.systemd}/bin/systemd-ac-power; do
        ${pkgs.coreutils}/bin/sleep 30
        timeout=$((timeout - 30))
        if [ "$timeout" -le 0 ]; then
          echo "restic-backups-persist: Timeout waiting for AC power — skipping backup today"
          exit 1
        fi
      done

      echo "restic-backups-persist: AC power detected — all checks passed. Starting backup!"
    '';
  in {
    ExecCondition = "${acPowerCheck}";
    Restart = "on-failure";
    RestartSec = "5min";
  };
}
