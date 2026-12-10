{
  home-manager,
  pkgs,
  extraSpecialArgs,
  ...
}:

let
  commonModules = [
    ../modules/base.nix
    ../modules/dev.nix
    ../modules/playwright.nix
    {
      home.packages = [ pkgs.qsv pkgs.deno pkgs.localtunnel ];
      programs.java.enable = true;
      programs.go.enable = true;
    }
  ];
  mkHome = extraModules: home-manager.lib.homeManagerConfiguration {
    inherit pkgs extraSpecialArgs;
    modules = commonModules ++ extraModules;
  };
  multica = pkgs.callPackage ../apps/multica.nix { };
in {
  "tshm@tp" = mkHome [
    {
      systemd.user.services.multica = {
        Unit = {
          Description = "Multica selfhost daemon";
          StartLimitBurst = 10;
          StartLimitIntervalSec = "infinity";
        };
        Service = {
          ExecStart = "/usr/local/bin/multica daemon start --profile selfhost";
          Restart = "on-failure";
        };
        Install.WantedBy = [ "default.target" ];
      };
    }
  ];

  "tshm@agent2" = mkHome [
    ({ lib, ... }: {
      age.secrets = lib.mkForce { };
      home.packages = [ multica pkgs.codex ];
    })
  ];
}
