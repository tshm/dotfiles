{ pkgs, ... }:
let
  version = "0.17.3";
in pkgs.runCommand "multica-${version}" {
  src = pkgs.fetchurl {
    url = "https://github.com/multica-ai/multica/releases/download/v${version}/multica-cli-${version}-linux-amd64.tar.gz";
    hash = "sha256-h892vvb9gdq0Q0Iy5BScl1NeU/Mj4bGwHZQoZLoBsDo=";
  };
} ''
  mkdir -p "$out/bin"
  tar -xzf "$src" -C "$out/bin" multica
''
