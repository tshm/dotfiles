{ nixos-hardware, twindesk, user, lib, pkgs, ... }: {
  imports = [
    ./hardware-configuration.nix
    ./fingerprint.nix
    twindesk.nixosModules.default
    nixos-hardware.nixosModules.common-pc
    nixos-hardware.nixosModules.common-pc-ssd
    nixos-hardware.nixosModules.common-cpu-intel
    nixos-hardware.nixosModules.common-gpu-intel
  ];
  services.auto-cpufreq.enable = lib.mkForce false;
  powerManagement.cpuFreqGovernor = "powersave";
  # BlueZ 5.88 fixes A2DP reconnects that discard cached remote endpoints.
  hardware.bluetooth.package =
    if lib.versionAtLeast pkgs.bluez.version "5.88" then
      pkgs.bluez
    else if pkgs.bluez.version != "5.87" then
      throw ''
        BlueZ ${pkgs.bluez.version}: this A2DP backport is only for BlueZ 5.87.
        Update nixpkgs to BlueZ 5.88 or newer.
      ''
    else
      pkgs.bluez.overrideAttrs (old: {
        patches = old.patches ++ [
          (pkgs.fetchurl {
            url = "https://github.com/bluez/bluez/commit/b7d71e5067856b0daf2f1f73b3fc95483236610e.patch";
            hash = "sha256-xwiE0vJLVuXJL9o0PMkGPzPp/ugQWEStkpB0mfYjeYA=";
          })
        ];
      });
  environment.systemPackages = [ (import ../../homes/apps/orca-ide.nix { inherit pkgs; }) ];
  programs.twindesk = {
    enable = true;
    inherit user;
    enableWifiDirect = false;
  };
  # Keep local pairing traffic on the LAN while an Exit Node is active.
  services.tailscale.extraSetFlags = [ "--exit-node-allow-lan-access=true" ];
  # Keep TwinDesk's input-group access after hardware.uinput's default rule.
  services.udev.extraRules = lib.mkAfter ''
    KERNEL=="uinput", GROUP="input", MODE="0660", OPTIONS+="static_node=uinput"
  '';
}
