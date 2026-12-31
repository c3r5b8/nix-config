{
  pkgs,
  config,
  lib,
  ...
}: let
  themeSwitch = pkgs.writeShellApplication {
    name = "switch-theme";
    runtimeInputs = with pkgs; [sway coreutils procps jq];
    text = ''
      #!/usr/bin/env bash

      CONFIG_DIR="$HOME/.config"
      THEME_FILE="$HOME/.config/current_theme/theme"

      set_theme() {
      	local theme=$1

      	# btop
      	ln -sf "$CONFIG_DIR/btop/themes/$theme.theme" "$CONFIG_DIR/btop/themes/theme.theme"
      	pkill -12 btop || true

      	# dunst
      	ln -sf "$CONFIG_DIR/dunst/$theme" "$CONFIG_DIR/dunst/dunstrc"
      	pkill dunst || true

      	# fuzzel
      	ln -sf "$CONFIG_DIR/fuzzel/$theme" "$CONFIG_DIR/fuzzel/theme.ini"

      	# waybar
      	ln -sf "$CONFIG_DIR/waybar/$theme" "$CONFIG_DIR/waybar/theme.css"

      	# sway
      	ln -sf "$CONFIG_DIR/sway/$theme" "$CONFIG_DIR/sway/theme"
      	# Preserve HEADLESS-1 state across sway reload
      	if [[ -n "''${XDG_RUNTIME_DIR:-}" ]]; then
      		local headless_state="$XDG_RUNTIME_DIR/sway-headless.conf"
      		local headless_active
      		headless_active=$(swaymsg -t get_outputs -r 2>/dev/null | jq -r '.[] | select(.name == "HEADLESS-1") | .active' 2>/dev/null || true)
      		if [[ $headless_active == "true" ]]; then
      			printf 'output HEADLESS-1 enable\n' >"$headless_state"
      		else
      			rm -f "$headless_state"
      		fi
      	fi
      	swaymsg reload

      	# foot signal
      	if [[ $theme == "light" ]]; then
      		pkill -10 foot || true
      	elif [[ $theme == "dark" ]]; then
      		pkill -12 foot || true
      	fi

      	# Write current theme to file
      	echo "$theme" >"$THEME_FILE"

      	echo "Switched to $theme theme."
      }

      if [ $# -ne 1 ]; then
      	echo "Usage: $0 [dark|light|toggle|load]"
      	exit 1
      fi

      action=$1

      case $action in
      dark)
      	set_theme "dark"
      	;;
      light)
      	set_theme "light"
      	;;
      toggle)
      	if [ -f "$THEME_FILE" ]; then
      		current=$(cat "$THEME_FILE")
      		if [ "$current" == "dark" ]; then
      			set_theme "light"
      		else
      			set_theme "dark"
      		fi
      	else
      		set_theme "light"
      	fi
      	;;
      load)
      	if [ -f "$THEME_FILE" ]; then
      		current=$(cat "$THEME_FILE")
      		set_theme "$current"
      	else
      		set_theme "light"
      	fi
      	;;
      *)
      	echo "Invalid argument: $action. Use dark, light, toggle, or load."
      	exit 1
      	;;
      esac

    '';
  };
  workspaceSwitch = pkgs.writeShellApplication {
    name = "sway-workspace-switch";
    runtimeInputs = with pkgs; [sway jq];
    text = ''
      #!/usr/bin/env bash
      if [[ -z "$1" ]]; then
        echo "Usage: $0 <number> [move]" >&2
        exit 1
      fi

      current_output=$(swaymsg -t get_outputs -r | jq -r '.[] | select(.focused) | .name')

      declare -A baseMap
      ${lib.concatStringsSep "\n" (lib.mapAttrsToList (out: base: "baseMap[${out}]=${toString base}") config.custom.sway.outputToBase)}

      base="''${baseMap[$current_output]:-}"
      if [[ -z "$base" ]]; then
        echo "Unknown output: $current_output" >&2
        echo "Add it to custom.sway.outputToBase in your Nix config" >&2
        exit 1
      fi

      workspace_number=$((base + $1))

      set +u
      if [[ "$2" == "move" ]]; then
        swaymsg move container to workspace number "$workspace_number"
      else
        swaymsg workspace number "$workspace_number"
      fi
      set -u
    '';
  };
  volumeHelper = pkgs.writeShellApplication {
    name = "volume-helper";
    text = ''
      #!/bin/sh
      if ! command -v pactl >/dev/null; then
          exit 0
      fi

      # pactl output depends on the current locale
      export LANG=C.UTF-8 LC_ALL=C.UTF-8

      DEFAULT_STEP=5
      LIMIT=''${LIMIT:-100}
      SINK="@DEFAULT_SINK@"

      clamp() {
          if [ "$1" -lt 0 ]; then
              echo "0"
          elif [ "$1" -gt "$LIMIT" ]; then
              echo "$LIMIT"
          else
              echo "$1"
          fi
      }

      get_sink_volume() {
          ret=$(pactl get-sink-volume "$1")
          ret=''${ret%%%*}
          ret=''${ret##* }
          echo "$ret"
      }

      CHANGE=0
      VOLUME=-1

      # Safer argument parsing (fixes "$1: unbound variable" under `set -u`)
      while [ $# -gt 0 ]; do
          case "$1" in
              --sink)
                  SINK=''${2:-$SINK}
                  shift 2 ;;
              -l|--limit)
                  LIMIT=''${2:-$LIMIT}
                  shift 2 ;;
              --set-volume)
                  VOLUME=''${2:-$VOLUME}
                  shift 2 ;;
              -i|--increase)
                  CHANGE=''${2:-$DEFAULT_STEP}
                  shift 2 ;;
              -d|--decrease)
                  CHANGE="-''${2:-$DEFAULT_STEP}"
                  shift 2 ;;
              *)
                  break ;;
          esac
      done

      if [ "$CHANGE" -ne 0 ]; then
          VOLUME=$(get_sink_volume "$SINK")
          VOLUME=$((VOLUME + CHANGE))
          pactl set-sink-volume "$SINK" "$(clamp "$VOLUME")%"
      elif [ "$VOLUME" -ge 0 ]; then
          pactl set-sink-volume "$SINK" "$(clamp "$VOLUME")%"
      fi

      # Display desktop notification
      if ! command -v ${lib.getExe pkgs.libnotify} >/dev/null; then
          exit 0
      fi

      VOLUME=$(get_sink_volume "$SINK")
      TEXT="Volume: ''${VOLUME}%"

      case $(pactl get-sink-mute "$SINK") in
          *yes*)
              TEXT="Volume: muted"
              VOLUME=0
              ;;
      esac

      ${lib.getExe pkgs.libnotify} \
          --app-name sway \
          --expire-time 800 \
          --hint string:x-canonical-private-synchronous:volume \
          --hint "int:value:$VOLUME" \
          --transient \
          "$TEXT"
    '';
  };
in {
  config.home.packages = [themeSwitch pkgs.pavucontrol pkgs.wl-clipboard];
  config.xdg.configFile."sway/light".source = ./theme_light;
  config.xdg.configFile."sway/dark".source = ./theme_dark;

  config.xdg.configFile."sway/light.jpg".source = ./light.jpg;
  config.xdg.configFile."sway/dark.png".source = ./dark.png;

  options.custom.sway.outputToBase = lib.mkOption {
    type = lib.types.attrsOf lib.types.int;
    default = {
      "eDP-1" = 0;
      "HDMI-A-1" = 10;
      "HEADLESS-1" = 20;
    };
  };
  options.custom.sway.startup = lib.mkOption {
    type = lib.types.listOf (lib.types.submodule {
      options = {
        command = lib.mkOption {
          type = lib.types.str;
          description = "Command that will be executed on startup.";
        };

        always = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "Whether to run command on each sway restart.";
        };
      };
    });
    default = [];
  };
  config.services.playerctld.enable = true;
  config.services.darkman = {
    enable = true;
    settings = {
      lat = 50.25;
      lng = 28.66;
      usegeoclue = false;
      dbusserver = true;
      portal = false;
    };
    scripts = {
      switch-theme = ''
        exec ${lib.getExe themeSwitch} "$1"
      '';
    };
  };
  config.systemd.user.services.darkman.Unit.After = [
    "graphical-session.target"
    "foot.service"
  ];
  config.wayland.windowManager.sway = {
    enable = true;
    config = {
      startup =
        [
          {command = "${lib.getExe pkgs.dunst}";}
          {command = "${lib.getExe pkgs.autotiling}";}
          {command = "${lib.getExe pkgs.swaykbdd}";}
          {command = "gtklock -d";}
          {command = "${pkgs.mate-polkit}/libexec/polkit-mate-authentication-agent-1";}
          {
            command = "pkill -12 btop";
            always = true;
          }
        ]
        ++ config.custom.sway.startup;
      input = {
        "type:touchpad" = {
          accel_profile = "adaptive";
          drag = "enabled";
          dwt = "enabled";
          drag_lock = "disabled";
          natural_scroll = "enabled";
          scroll_method = "two_finger";
          tap = "enabled";
        };
        "type:keyboard" = {
          xkb_layout = "us,ua";
          xkb_options = "grp:alt_shift_toggle,caps:escape";
          xkb_capslock = "disabled";
        };
      };

      seat = {
        "*" = {
          hide_cursor = "30000";
          xcursor_theme = "Bibata-Original-Ice 24";
        };
      };

      floating.modifier = "Mod4";

      workspaceOutputAssign = lib.flatten (lib.mapAttrsToList (
          output: base:
            map (i: {
              workspace = toString (base + i);
              output = output;
            }) (lib.range 1 10)
        )
        config.custom.sway.outputToBase);

      keybindings =
        {
          "Mod4+space" = "exec ${lib.getExe' pkgs.foot "footclient"}";
          "Mod4+Shift+q" = "kill";
          "Mod4+d" = "exec ${lib.getExe pkgs.fuzzel} --cache=/home/c3r5b8/.cache/fuzzel/fuzzel";
          "Mod4+v" = "exec ${lib.getExe pkgs.cliphist} list | ${lib.getExe pkgs.fuzzel} --dmenu --with-nth 2 -w 100 -l 20 | ${lib.getExe pkgs.cliphist} decode | ${lib.getExe' pkgs.wl-clipboard "wl-copy"}";
          "Mod4+c" = "exec ${lib.getExe pkgs.hyprpicker} | ${lib.getExe' pkgs.wl-clipboard "wl-copy"}";
          "Mod4+Shift+c" = "reload";
          "Mod4+Shift+e" = "exec swaymsg exit";
          "Mod4+Shift+t" = "exec ${lib.getExe pkgs.darkman} toggle";
          "Mod4+Escape" = "exec gtklock -d";
          "Mod4+f" = "fullscreen";
          "Mod4+Shift+space" = "floating toggle";

          "Mod4+h" = "focus left";
          "Mod4+j" = "focus down";
          "Mod4+k" = "focus up";
          "Mod4+l" = "focus right";

          "Mod4+Shift+h" = "move left";
          "Mod4+Shift+j" = "move down";
          "Mod4+Shift+k" = "move up";
          "Mod4+Shift+l" = "move right";

          "--locked XF86AudioPlay" = "exec ${lib.getExe pkgs.playerctl} play-pause";
          "--locked XF86AudioStop" = "exec ${lib.getExe pkgs.playerctl} stop";

          "--locked XF86AudioNext" = "exec ${lib.getExe pkgs.playerctl} next";
          "--locked XF86AudioPause" = "exec ${lib.getExe pkgs.playerctl} pause";
          "--locked XF86AudioPrev" = "exec ${lib.getExe pkgs.playerctl} previous";

          "Print" = "exec ${lib.getExe pkgs.sway-contrib.grimshot} copy anything";
          "Ctrl+Print" = "exec ${lib.getExe pkgs.sway-contrib.grimshot} savecopy anything";
          "Shift+Print" = "exec ${lib.getExe pkgs.sway-contrib.grimshot} save anything - | ${lib.getExe pkgs.swappy} -f -";

          "--locked XF86AudioRaiseVolume" = "exec ${lib.getExe volumeHelper} --increase 5";
          "--locked XF86AudioLowerVolume" = "exec ${lib.getExe volumeHelper} --decrease 5";
          "--locked XF86AudioMute" = "exec pactl set-sink-mute @DEFAULT_SINK@ toggle && ${lib.getExe volumeHelper}";
          "--locked XF86AudioMicMute" = "exec pactl set-source-mute @DEFAULT_SOURCE@ toggle";
        }
        // (let
          keys = ["1" "2" "3" "4" "5" "6" "7" "8" "9" "0"];
        in
          lib.listToAttrs (lib.concatLists (lib.imap0 (i: key: let
              n = i + 1;
            in [
              {
                name = "Mod4+${key}";
                value = "exec ${lib.getExe workspaceSwitch} ${toString n}";
              }
              {
                name = "Mod4+Shift+${key}";
                value = "exec ${lib.getExe workspaceSwitch} ${toString n} move";
              }
            ])
            keys)));

      bindkeysToCode = true;
      gaps.smartBorders = "on";
      window = {
        border = 4;
        titlebar = false;
      };
      bars = [{command = "${lib.getExe pkgs.waybar}";}];
      defaultWorkspace = "workspace number 1";
      modes = {};
    };
    extraConfig = ''
      include theme

      bindgesture swipe:3:left workspace next
      bindgesture swipe:3:right workspace prev
      bindgesture swipe:3:up workspace next
      bindgesture swipe:3:down workspace prev


      set $brightness_notification_cmd  VALUE=$(${lib.getExe pkgs.brightnessctl} i | grep -i current | awk '{print $4}' | sed 's/(//' | sed 's/)//') && \
              ${lib.getExe pkgs.libnotify} -e -h string:x-canonical-private-synchronous:brightness \
                  -h "int:value:$VALUE" -t 800 "Brightness: ''${VALUE}"

      bindsym --locked XF86MonBrightnessDown exec ${lib.getExe pkgs.brightnessctl} -q set 5%- -n && $brightness_notification_cmd
      bindsym --locked XF86MonBrightnessUp exec ${lib.getExe pkgs.brightnessctl} -q set +5% && $brightness_notification_cmd

      output HEADLESS-1 disable
      include $XDG_RUNTIME_DIR/sway-headless.conf
    '';
  };
}
