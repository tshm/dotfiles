{ pkgs, ... }:
let
  version = "0.19.0";
in pkgs.runCommand "multica-${version}" {
  src = pkgs.fetchurl {
    url = "https://github.com/multica-ai/multica/releases/download/v${version}/multica-cli-${version}-linux-amd64.tar.gz";
    hash = "sha256-oVup1GrWgQBbZOidiX0pOKrtZ/AgZOwyc5Ljy7J5uI8=";
  };
} ''
  mkdir -p "$out/bin"
  tar -xzf "$src" -C "$out/bin" multica
''
