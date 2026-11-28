{ self }:
{ config, lib, pkgs, ... }:
let
  cfg = config.services.ojuny-wvkbd;
  package = self.packages.${pkgs.stdenv.hostPlatform.system}.default;

  color = name: alpha:
    let value = cfg.colors.${name}.hex or "#000000";
    in lib.removePrefix "#" value + alpha;

  args = [
    "--hidden"
    "--no-popup"
    "-H"
    (toString cfg.portraitHeight)
    "-L"
    (toString cfg.landscapeHeight)
    "-R"
    (toString cfg.rounding)
    "--wayland-layer"
    "top"
    "--fn"
    "${cfg.fontFamily} ${toString cfg.fontSize}"
  ]
  ++ lib.optionals (cfg.maxWidth > 0) [
    "--max-width"
    (toString cfg.maxWidth)
  ]
  ++ lib.optionals (cfg.colors != { }) [
    "--bg"
    (color "defaultBackground" "cc")
    "--fg"
    (color "lighterBackground" "ff")
    "--fg-sp"
    (color "selectionBackground" "ff")
    "--press"
    (color "comments" "ff")
    "--press-sp"
    (color "darkForeground" "ff")
    "--swipe"
    (color "comments" "ff")
    "--swipe-sp"
    (color "darkForeground" "ff")
    "--text"
    (color "defaultForeground" "ff")
    "--text-sp"
    (color "functions" "ff")
    "--text-press"
    (color "defaultBackground" "ff")
    "--text-press-sp"
    (color "defaultBackground" "ff")
  ];

  runner = pkgs.writeShellApplication {
    name = "ojuny-osk-run";
    runtimeInputs = [ package ];
    text = ''
      auto="''${OJUNY_OSK_AUTO:-${if cfg.auto then "1" else "0"}}"
      args=( ${lib.escapeShellArgs args} )
      args+=(--auto-state "''${XDG_RUNTIME_DIR:-/tmp}/ojuny-osk-auto")
      if [ "$auto" = "1" ]; then
        args+=(--auto)
      fi
      exec wvkbd-mobintl "''${args[@]}"
    '';
  };

  trigger = pkgs.writeShellApplication {
    name = "ojuny-osk-trigger";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.gnused
      pkgs.jq
      pkgs.systemd
    ];
    text = ''
      apps=( ${lib.escapeShellArgs cfg.triggerApps} )
      titles=( ${lib.escapeShellArgs cfg.triggerTitles} )
      state="''${XDG_RUNTIME_DIR:-/tmp}/ojuny-osk-auto"
      shown=0

      auto_enabled() {
        auto="$(systemctl --user show-environment 2>/dev/null | sed -n 's/^OJUNY_OSK_AUTO=//p' | head -n 1)"
        [ "$auto" != "0" ]
      }

      keyboard_pid() {
        systemctl --user show -p MainPID --value ojuny-osk.service 2>/dev/null || true
      }

      show_keyboard() {
        pid="$(keyboard_pid)"
        if [ "$pid" = "" ] || [ "$pid" = "0" ]; then
          systemctl --user start ojuny-osk.service || return 0
          sleep 0.1
          pid="$(keyboard_pid)"
        fi
        [ "$pid" != "" ] && [ "$pid" != "0" ] && kill -s USR2 "$pid" 2>/dev/null || true
      }

      hide_keyboard() {
        pid="$(keyboard_pid)"
        [ "$pid" != "" ] && [ "$pid" != "0" ] && kill -s USR1 "$pid" 2>/dev/null || true
      }

      matches() {
        local appid="$1" title="$2" pattern
        for pattern in "''${apps[@]}"; do
          [ "$appid" = "$pattern" ] && return 0
        done
        for pattern in "''${titles[@]}"; do
          case "$title" in
            *"$pattern"*) return 0 ;;
          esac
        done
        return 1
      }

      while IFS=$'\t' read -r appid title; do
        [ -n "$appid" ] || continue
        if ! auto_enabled; then
          shown=0
          continue
        fi
        if matches "$appid" "$title"; then
          show_keyboard
          shown=1
        elif [ "$shown" = "1" ]; then
          if [ "$(cat "$state" 2>/dev/null || printf 0)" = "1" ]; then
            shown=0
            continue
          fi
          hide_keyboard
          shown=0
        fi
      done < <(bash -c ${lib.escapeShellArg cfg.focusCommand} 2>/dev/null || true)
    '';
  };
in
{
  options.services.ojuny-wvkbd = {
    enable = lib.mkEnableOption "the Ojuny wvkbd on-screen keyboard";
    auto = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Show the keyboard when a text field takes focus.";
    };
    portraitHeight = lib.mkOption {
      type = lib.types.ints.positive;
      default = 300;
      description = "Keyboard height while the display is upright.";
    };
    landscapeHeight = lib.mkOption {
      type = lib.types.ints.positive;
      default = 200;
      description = "Keyboard height while the display is sideways.";
    };
    rounding = lib.mkOption {
      type = lib.types.ints.unsigned;
      default = 12;
      description = "Corner radius of the keys.";
    };
    fontSize = lib.mkOption {
      type = lib.types.ints.positive;
      default = 20;
      description = "Key label size in points.";
    };
    fontFamily = lib.mkOption {
      type = lib.types.str;
      default = "sans-serif";
      description = "Font family used for the key labels.";
    };
    colors = lib.mkOption {
      type = lib.types.attrs;
      default = { };
      description = "Named palette colours with a hex field, used for the wvkbd colours.";
    };
    target = lib.mkOption {
      type = lib.types.str;
      default = "graphical-session.target";
      description = "Systemd user target that starts the keyboard.";
    };
    maxWidth = lib.mkOption {
      type = lib.types.ints.unsigned;
      default = 0;
      description = "Maximum keyboard width in pixels; 0 uses the full output width.";
    };
    triggerApps = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Application ids that show the keyboard when focused.";
    };
    triggerTitles = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Title substrings that show the keyboard when focused.";
    };
    focusCommand = lib.mkOption {
      type = lib.types.str;
      default = "mmsg watch focusing-client | jq -r '[.appid, .title] | @tsv'";
      description = "Command that streams the focused app id and title as tab-separated lines.";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ package ];

    systemd.user.services.ojuny-osk = {
      description = "Ojuny on-screen keyboard";
      partOf = [ cfg.target ];
      wantedBy = [ cfg.target ];
      serviceConfig = {
        Type = "exec";
        ExecStart = "${runner}/bin/ojuny-osk-run";
        Restart = "on-failure";
        RestartSec = 1;
      };
    };

    systemd.user.services.ojuny-osk-trigger = lib.mkIf (cfg.triggerApps != [ ] || cfg.triggerTitles != [ ]) {
      description = "Show the on-screen keyboard for configured applications";
      partOf = [ cfg.target ];
      wantedBy = [ cfg.target ];
      after = [ "ojuny-osk.service" ];
      serviceConfig = {
        Type = "simple";
        ExecStart = "${trigger}/bin/ojuny-osk-trigger";
        Restart = "on-failure";
        RestartSec = 2;
      };
    };
  };
}
