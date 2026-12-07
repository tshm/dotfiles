{ nixpkgs, crossPkgs, ... }@args:

let
  base = import ./base.nix;
  gui = import ./gui.nix;
  system = "x86_64-linux";
  specialArgs = args // { inherit system; };
in {
  "installer" = nixpkgs.lib.nixosSystem {
    inherit system;
    modules = [
      ({ modulesPath, pkgs, ... }: {
        imports = [
          (modulesPath + "/installer/cd-dvd/installation-cd-minimal.nix")
        ];
        nix.settings.experimental-features = [ "nix-command" "flakes" ];
        environment.systemPackages = [ pkgs.git ];
      })
    ];
  };

  "migration-installer" = nixpkgs.lib.nixosSystem {
    inherit system;
    modules = [ ./migration-installer.nix ];
  };

  "tp" = nixpkgs.lib.nixosSystem {
    inherit system;
    inherit specialArgs;
    modules = [
      ./t440p
      (base {
        host = "tp";
        forServer = true;
      })
    ];
  };

  "agent2" = nixpkgs.lib.nixosSystem {
    inherit system;
    inherit specialArgs;
    modules = [
      (base { host = "agent2"; forServer = true; })
      ({ lib, modulesPath, ... }: {
        imports = [ (modulesPath + "/installer/scan/not-detected.nix") ];
        boot.initrd.availableKernelModules = [ "xhci_pci" "ahci" "nvme" "usb_storage" "sd_mod" "rtsx_usb_sdmmc" ];
        boot.kernelModules = [ "kvm-intel" ];
        hardware.cpu.intel.updateMicrocode = true;

        age.identityPaths = lib.mkForce [ "/var/lib/agent2-agenix/id_ed25519" ];
        age.secrets.user-password-hash.file =
          lib.mkForce "/var/lib/agent2-agenix/user-password-hash.age";

        fileSystems."/" = {
          device = "/dev/disk/by-partlabel/agent2-root";
          fsType = "btrfs";
          options = [ "compress=zstd:3" ];
        };
        fileSystems."/boot" = {
          device = "/dev/disk/by-partlabel/agent2-esp";
          fsType = "vfat";
          options = [ "umask=0077" ];
        };

        zramSwap.enable = true;
        services.logind.settings.Login = {
          HandleLidSwitch = "ignore";
          HandleLidSwitchExternalPower = "ignore";
        };
      })
    ];
  };

  "minf" = nixpkgs.lib.nixosSystem {
    inherit system;
    inherit specialArgs;
    modules = [ ./minf (base { host = "minf"; }) gui ];
  };

  "x360" = nixpkgs.lib.nixosSystem {
    inherit system;
    inherit specialArgs;
    modules = [ ./x360 (base { host = "x360"; }) gui ];
  };

  "usb" = nixpkgs.lib.nixosSystem {
    inherit system;
    inherit specialArgs;
    modules = [ ./usb (base { host = "usb"; }) gui ];
  };

  "spi_first" = nixpkgs.lib.nixosSystem {
    system = "aarch64-linux";
    specialArgs = specialArgs // { inherit nixpkgs crossPkgs; };
    modules = [
      ./spi
      (import ./spi/sd.nix)
      (base {
        host = "spi";
        forServer = true;
      })
    ];
  };

  "spi" = nixpkgs.lib.nixosSystem {
    system = "aarch64-linux";
    specialArgs = specialArgs // { inherit nixpkgs crossPkgs; };
    modules = [
      ./spi
      (import ./spi/prod.nix)
      (base {
        host = "spi";
        forServer = true;
      })
    ];
  };
}
