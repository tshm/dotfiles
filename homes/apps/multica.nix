{ pkgs, ... }:
let
  version = "0.17.0";
in pkgs.runCommand "multica-${version}" {
  src = pkgs.fetchurl {
    url = "https://github.com/multica-ai/multica/releases/download/v${version}/multica-cli-${version}-linux-amd64.tar.gz";
    hash = "sha256-YUcN1d9Hz99KunTs3btyHEOGjwok1XVC/k/YxIjd7+g=";
  };
} ''
  mkdir -p "$out/bin"
  tar -xzf "$src" -C "$out/bin" multica
''
