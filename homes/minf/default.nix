{
  home-manager,
  pkgs,
  extraSpecialArgs,
  ...
}:

{
  "tshm@minf" = home-manager.lib.homeManagerConfiguration {
    inherit pkgs;
    inherit extraSpecialArgs;
    modules = [
      ../modules/base.nix
      ../modules/gui.nix
      ../modules/dev.nix
      {
        home.packages = [
          extraSpecialArgs.ardia.packages.${pkgs.stdenv.hostPlatform.system}.default
          pkgs.qsv
          pkgs.deno
          pkgs.localtunnel
          # pkgs.ollama
          # pkgs.lmstudio
        ];
        /*
        wayland.windowManager.hyprland.extraConfig = ''
          workspace=1, layoutopt:orientation:right
          workspace=2, layoutopt:orientation:left
        '';
        */
        programs.java = {
          enable = true;
        };
        programs.go = {
          enable = true;
        };
      }
    ];
  };
}
