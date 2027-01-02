{ pkgs, ... }@args:
let
  speakoflow = pkgs.callPackage ../homes/apps/speakoflow.nix { };
in
{
  imports = [
    args.mango.nixosModules.mango
    args.catppuccin.nixosModules.catppuccin
  ];
  hardware.graphics.enable = true;

  # Bluetooth
  hardware.bluetooth.enable = true;
  hardware.bluetooth.powerOnBoot = true;
  services.blueman.enable = true;

  powerManagement.resumeCommands = ''
    # ponytail: use BlueZ's saved devices; no machine-specific Bluetooth addresses.
    while read -r _ address _; do
      info=$(${pkgs.bluez}/bin/bluetoothctl info "$address")
      [[ $info == *"Icon: input-keyboard"* &&
         $info == *"Trusted: yes"* &&
         $info != *"Connected: yes"* ]] || continue

      if ! ${pkgs.bluez}/bin/bluetoothctl --timeout 15 connect "$address"; then
        echo "Bluetooth keyboard reconnect failed: $address" >&2
      fi
    done < <(${pkgs.bluez}/bin/bluetoothctl devices Paired)
  '';

  nixpkgs.overlays = [ args.nix-meltype.overlays.default ];
  i18n.inputMethod = {
    enable = true;
    type = "fcitx5";
    fcitx5.addons = [
      pkgs.fcitx5-mozc
      pkgs.fcitx5-gtk
      pkgs.fcitx5-meltype
    ];
  };
  services.xserver.xkb = {
    # Configure keymap in X11
    layout = "jp";
    variant = "";
  };

  systemd.user.services.polkit-gnome-authentication-agent-1 = {
    enable = true;
    description = "Authentication Agent";
    wantedBy = [ "graphical-session.target" ];
    wants = [ "graphical-session.target" ];
    after = [ "graphical-session.target" ];
    serviceConfig = {
      #Type = "Simple";
      ExecStart = "${pkgs.polkit_gnome}/libexec/polkit-gnome-authentication-agent-1";
      Restart = "on-failure";
      RestartSec = 5;
      TimeoutStopSec = 10;
    };
  };
  catppuccin = {
    enable = true;
    autoEnable = true;
    accent = "green";
  };

  programs.dconf = {
    enable = true;
  };
  programs.ydotool.enable = true;
  users.users.${args.user}.extraGroups = [
    "ydotool"
    "input"
  ];
  # programs.hyprland = { enable = true; };
  programs.mango = {
    enable = true;
  };
  programs.niri.enable = true;
  fonts = {
    enableDefaultPackages = true;
    packages = [
      pkgs.nerd-fonts.fira-code
      pkgs.noto-fonts-cjk-serif
      pkgs.noto-fonts-cjk-sans
      pkgs.noto-fonts-color-emoji
      pkgs.fira-code
      pkgs.source-han-serif
      pkgs.font-awesome
    ];
    fontconfig = {
      defaultFonts = {
        sansSerif = [ "Noto Sans CJK JP" ];
        serif = [ "Noto Serif CJK JP" ];
      };
    };
  };
  environment.sessionVariables = {
    NIXOS_OZONE_WL = "1";
    # IME
    GTK_IM_MODULE = "fcitx";
    QT_IM_MODULE = "fcitx";
    XMODIFIERS = "@im=fcitx";
    INPUT_METHOD = "fcitx";
    SDL_IM_MODULE = "fcitx";
  };
  services.xserver = {
    enable = true;
    displayManager.startx.enable = false;
  };
  services.displayManager.gdm.enable = false;
  services.desktopManager.gnome.enable = false;
  services.gnome.at-spi2-core.enable = true;
  security.rtkit.enable = true;
  services.pulseaudio.enable = false;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
    jack.enable = false;
    wireplumber = {
      enable = true;
      extraConfig = {
        "10-bluez-enhancements" = {
          "monitor.bluez.properties" = {
            "bluez5.enable-sbc-xq" = true;
            "bluez5.enable-msbc" = true;
            "bluez5.enable-hw-volume" = true;
            "bluez5.codecs" = [ "sbc_xq" "sbc" ];
          };
        };
        "15-bluetooth-default-output" = {
          "monitor.bluez.rules" = [
            {
              matches = [
                {
                  "node.name" = "~bluez_output.*";
                }
              ];
              actions = {
                update-props = {
                  "priority.driver" = 25000;
                  "priority.session" = 25000;
                };
              };
            }
            {
              matches = [
                { "device.name" = "~bluez_card.*"; }
              ];
              actions = {
                update-props = {
                  "bluez5.auto-connect" = [ "a2dp_sink" ];
                };
              };
            }
          ];
        };
        "10-alsa-devices" = {
          "monitor.alsa.rules" = [
            {
              matches = [
                { "device.name" = "~alsa_card.*"; }
              ];
              actions = {
                update-props = {
                  "api.alsa.use-acp" = true;
                  "api.acp.auto-profile" = "off";
                  "api.acp.auto-port" = true;
                };
              };
            }
          ];
        };
      };
    };
  };

  environment.systemPackages = [
    pkgs.mesa
    speakoflow
    # desktop environment related
    pkgs.niriswitcher
    pkgs.nirius
    pkgs.xwayland-satellite
    # args.noctalia.packages.${args.system}.default
    ##
    ##
    pkgs.wl-clipboard
    pkgs.p7zip
    pkgs.poppler
    pkgs.imagemagick
    pkgs.pavucontrol
    pkgs.alsa-tools
    pkgs.alsa-utils
    pkgs.pulseaudio
    args.waybar.packages.${args.system}.waybar
    pkgs.kitty
    pkgs.polkit_gnome
    #pkgs.lxqt.lxqt-policykit
    pkgs.libnotify
    pkgs.dconf
    pkgs.qt6Packages.qt6ct
    ## Flatpak
    # pkgs.xdg-desktop-portal
    # pkgs.xdg-desktop-portal-gtk
    # pkgs.xdg-desktop-portal-wlr
    # pkgs.xdg-desktop-portal-hyprland
  ];
}
