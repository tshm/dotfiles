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
  multica = pkgs.runCommand "multica-0.10.0" {
    src = pkgs.fetchurl {
      url = "https://github.com/multica-ai/multica/releases/download/v0.10.0/multica-cli-0.10.0-linux-amd64.tar.gz";
      hash = "sha256-u7O4ndxE3L++8RoPbOF7z0uMqVHSG7FOd6kHto9Mwac=";
    };
  } ''
    mkdir -p "$out/bin"
    tar -xzf "$src" -C "$out/bin" multica
  '';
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
