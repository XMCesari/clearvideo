# NixOS module: what the Arch package's install scriptlet (setcap) and clearvideo-setup-camera
# (engine/setup/loopback/install.sh) do, as configuration.
#
#   services.clearvideo = {
#     enable = true;
#     users = [ "alice" ];
#   };
self:
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.services.clearvideo;
  inherit (lib)
    mkEnableOption
    mkOption
    mkPackageOption
    mkIf
    mkDefault
    types
    optional
    ;
in
{
  options.services.clearvideo = {
    enable = mkEnableOption "ClearVideo, the webcam enhancer behind the \"ClearVideo\" virtual camera";

    package = mkOption {
      type = types.package;
      default = self.packages.${pkgs.stdenv.hostPlatform.system}.clearvideo;
      defaultText = lib.literalExpression "clearvideo.packages.\${system}.clearvideo";
      description = "The ClearVideo package.";
    };

    users = mkOption {
      type = types.listOf types.str;
      default = [ ];
      example = [ "alice" ];
      description = ''
        Users added to the `clearvideo` group, which owns the virtual camera. The engine opens it at login, before the
        login seat's ACL reaches the device, so that WirePlumber sees a camera when it first looks.
      '';
    };

    autoStart = mkOption {
      type = types.bool;
      default = true;
      description = ''
        Start the engine in every user's session (the user unit is wanted by default.target). Without it, each user
        enables it with `systemctl --user enable --now clearvideo`, or from the tray.
      '';
    };

    highPriority = mkOption {
      type = types.bool;
      default = true;
      description = ''
        Run the engine through a security wrapper with `cap_sys_nice`, which lets it use a HIGH-priority GPU queue so
        that other GPU work does not make it stutter. The engine runs as the user either way.
      '';
    };

    tray.autostart = mkOption {
      type = types.bool;
      default = true;
      description = "Start the tray (clearvideo-tray) in every graphical session through XDG autostart.";
    };

    camera = {
      enable = mkOption {
        type = types.bool;
        default = true;
        description = ''
          Set up v4l2loopback as the "ClearVideo" camera. Turn it off if you configure v4l2loopback yourself (e.g.
          programs.obs-studio.enableVirtualCamera): it then needs a device labelled "ClearVideo".
        '';
      };

      videoNr = mkOption {
        type = types.int;
        default = 42;
        description = "The loopback's device number: /dev/video<videoNr>.";
      };
    };
  };

  config = mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ];

    # RADV (Vulkan) and radeonsi's VA-API driver, through /run/opengl-driver.
    hardware.graphics.enable = mkDefault true;

    systemd.packages = [ cfg.package ];
    systemd.user.services.clearvideo = {
      wantedBy = optional cfg.autoStart "default.target";
      serviceConfig.ExecStart = mkIf cfg.highPriority [
        ""
        "${config.security.wrapperDir}/clearvideo run"
      ];
    };

    # The unit sets no NoNewPrivileges= (with it the kernel would ignore the capability): keep it that way.
    security.wrappers = mkIf cfg.highPriority {
      clearvideo = {
        source = lib.getExe cfg.package;
        capabilities = "cap_sys_nice+ep";
        owner = "root";
        group = "root";
      };
    };

    environment.etc."xdg/autostart/clearvideo-tray.desktop" = mkIf cfg.tray.autostart {
      source = "${cfg.package}/share/applications/clearvideo-tray.desktop";
    };

    users.groups.clearvideo = { };
    users.users = lib.genAttrs cfg.users (_: {
      extraGroups = [ "clearvideo" ];
    });

    boot = mkIf cfg.camera.enable {
      extraModulePackages = [ config.boot.kernelPackages.v4l2loopback ];
      kernelModules = [ "v4l2loopback" ];
      extraModprobeConfig = ''
        options v4l2loopback devices=1 video_nr=${toString cfg.camera.videoNr} card_label="ClearVideo" exclusive_caps=1 max_buffers=2
      '';
    };

    services.udev.extraRules = mkIf cfg.camera.enable ''
      SUBSYSTEM=="video4linux", KERNEL=="video${toString cfg.camera.videoNr}", ATTR{name}=="ClearVideo", GROUP="clearvideo", MODE="0660"
    '';
  };
}
