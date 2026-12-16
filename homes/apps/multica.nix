{ pkgs, ... }:
let
  version = "0.16.0";
in pkgs.runCommand "multica-${version}" {
  src = pkgs.fetchurl {
    url = "https://github.com/multica-ai/multica/releases/download/v${version}/multica-cli-${version}-linux-amd64.tar.gz";
    hash = "sha256-WpSVtlWUF3Ib+rfLl3yfHFYyTJhJo8Esukbw4ASqtJM=";
  };
} ''
  mkdir -p "$out/bin"
  tar -xzf "$src" -C "$out/bin" multica
''
