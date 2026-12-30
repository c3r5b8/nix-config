{pkgs, ...}: {
  boot.initrd.systemd = {
    services.impermance-btrfs-rolling-root = {
      description = "Archiving existing BTRFS root subvolume and creating a fresh one";
      unitConfig.DefaultDependencies = false;
      serviceConfig = {
        Type = "oneshot";
        # NOTE: to be able to see errors in your script do this
        # StandardOutput = "journal+console";
        # StandardError = "journal+console";
      };
      requiredBy = ["initrd.target"];
      before = ["sysroot.mount"];
      requires = ["initrd-root-device.target"];
      after = [
        "initrd-root-device.target"
        "local-fs-pre.target"
      ];
      script = ''
        mkdir /btrfs_tmp
        mount -o noatime,compress-force=zstd:1,discard=async,space_cache=v2 /dev/disk/by-partlabel/disk-nvme0-root /btrfs_tmp

        mkdir -p /btrfs_tmp/old_roots

        if [ -e /btrfs_tmp/@ ]; then
            max_num=$(ls -1 /btrfs_tmp/old_roots 2>/dev/null | sort -n | tail -1)
            if [ -z "$max_num" ]; then
                next=1
            else
                next=$((max_num + 1))
            fi
            mv /btrfs_tmp/@ "/btrfs_tmp/old_roots/$next"
        fi

        delete_subvolume_recursively() {

            if [ $(stat -c %i "$1") -ne 256 ]; then return; fi

            btrfs subvolume list -o "$1" | cut -f 9- -d ' ' |
            while read i; do
                delete_subvolume_recursively "/btrfs_tmp/$i"
            done
            btrfs subvolume delete "$1"
        }

        snapshots=$(ls -1 /btrfs_tmp/old_roots 2>/dev/null | sort -n)
        count=$(echo "$snapshots" | wc -l)
        if [ "$count" -gt 15 ]; then
            echo "$snapshots" | head -n $((count - 15)) | while read num; do
                delete_subvolume_recursively "/btrfs_tmp/old_roots/$num"
            done
        fi


        btrfs subvolume create /btrfs_tmp/@

        umount /btrfs_tmp
      '';
    };

    extraBin = {
      "mkdir" = "${pkgs.coreutils}/bin/mkdir";
      "ls" = "${pkgs.coreutils}/bin/ls";
      "sort" = "${pkgs.coreutils}/bin/sort";
      "tail" = "${pkgs.coreutils}/bin/tail";
      "mv" = "${pkgs.coreutils}/bin/mv";
      "stat" = "${pkgs.coreutils}/bin/stat";
      "btrfs" = "${pkgs.btrfs-progs}/bin/btrfs";
      "cut" = "${pkgs.coreutils}/bin/cut";
      "wc" = "${pkgs.coreutils}/bin/wc";
      "head" = "${pkgs.coreutils}/bin/head";
      "echo" = "${pkgs.coreutils}/bin/echo";
      # mount & umount already exist in the initrd
    };
  };

  fileSystems."/persist".neededForBoot = true;

  services.journald.settings.Journal.SystemMaxUse = "200M";

  environment.persistence."/persist/system" = {
    enable = true;
    hideMounts = true;
    directories = [
      "/var/lib/nixos"
      "/var/lib/systemd/backlight"
      "/var/lib/systemd/timers"
      "/var/lib/bluetooth"
      "/etc/NetworkManager/system-connections"
      "/var/log"
    ];
    files = [
      "/etc/machine-id"
      "/etc/ssh/ssh_host_ed25519_key"
      "/etc/ssh/ssh_host_ed25519_key.pub"
      "/etc/ssh/ssh_host_rsa_key"
      "/etc/ssh/ssh_host_rsa_key.pub"
    ];
  };
  environment.persistence."/persist/c3r5b8" = {
    enable = true;
    hideMounts = true;
    users.c3r5b8 = {
      directories = [
        "desktop"
        "docs"
        "downloads"
        "music"
        "pictures"
        "public"
        "temp"
        "videos"
        "dev"
        {
          directory = ".ssh";
          mode = "0700";
        }
        ".config/sops/age"
        ".config/remmina"
        ".config/current_theme"
        ".local/share/Steam"
        ".local/share/remmina"
        ".mozilla/"
        ".thunderbird"
        ".local/share/TelegramDesktop/tdata"
        ".local/share/fish"
        ".local/share/nvim"
        ".local/share/PrismLauncher"
        ".local/state/nvim"
        ".local/state/wireplumber"
        ".local/state/ddc-wrapper"
        ".config/sh.cider.genten"
        ".config/inkscape"
        ".config/obsidian"
        ".config/qBittorrent"
        ".config/mozilla"
        ".config/sunshine"
        ".config/superProductivity"
        ".local/share/krita"
        ".config/sdrpp"
        ".config/wireshark"
        ".config/GIMP"
        ".local/share/jellyfin-desktop"
        ".local/share/MikroTik"
        ".config/Moonlight Game Streaming Project"
        ".config/heroic"
        ".cache/cliphist"
        "games"
        ".config/Signal"
        ".cache/fuzzel"
      ];
      files = [
        {
          file = ".config/kritarc";
          method = "symlink";
        }
        {
          file = ".config/kritadisplayrc";
          method = "symlink";
        }
      ];
    };
  };
  systemd.tmpfiles.rules = [
    "f /persist/c3r5b8/home/c3r5b8/.config/kritarc 0644 c3r5b8 users -"
    "f /persist/c3r5b8/home/c3r5b8/.config/kritadisplayrc 0644 c3r5b8 users -"
  ];
  system.activationScripts.bootstrapPersistHome = {
    deps = ["users" "groups"];
    text = ''
      ${pkgs.coreutils}/bin/mkdir -p /persist/c3r5b8
      if [ "$(${pkgs.coreutils}/bin/stat -c %U /persist/c3r5b8)" != "c3r5b8" ]; then
        ${pkgs.coreutils}/bin/chown c3r5b8:users /persist/c3r5b8
        ${pkgs.coreutils}/bin/chmod 0700 /persist/c3r5b8
      fi
      if [ -d /persist/c3r5b8/home/c3r5b8 ] && [ "$(${pkgs.coreutils}/bin/stat -c %U /persist/c3r5b8/home/c3r5b8)" != "c3r5b8" ]; then
        ${pkgs.coreutils}/bin/chown c3r5b8:users /persist/c3r5b8/home/c3r5b8
        ${pkgs.coreutils}/bin/chmod 0700 /persist/c3r5b8/home/c3r5b8
      fi
      if [ -d /persist/c3r5b8/home/c3r5b8/.ssh ] && [ "$(${pkgs.coreutils}/bin/stat -c %U /persist/c3r5b8/home/c3r5b8/.ssh)" != "c3r5b8" ]; then
        ${pkgs.coreutils}/bin/chown -R c3r5b8:users /persist/c3r5b8/home/c3r5b8/.ssh
        ${pkgs.coreutils}/bin/chmod 0700 /persist/c3r5b8/home/c3r5b8/.ssh
      fi
    '';
  };
  system.activationScripts.createPersistentStorageDirs.deps = ["bootstrapPersistHome"];

  programs.fuse.userAllowOther = true;
}
