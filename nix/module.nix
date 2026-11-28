{ self }:
{ config, lib, pkgs, ... }:
let
  cfg = config.services.ojuny-wvkbd;
  package = self.packages.${pkgs.system}.default;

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
      if [ "$auto" = "1" ]; then
        args+=(--auto)
      fi
      exec wvkbd-mobintl "''${args[@]}"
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
  };
}
