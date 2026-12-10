{ pkgs, ... }:
let
  version = "0.14.3";
in pkgs.runCommand "multica-${version}" {
  src = pkgs.fetchurl {
    url = "https://github.com/multica-ai/multica/releases/download/v${version}/multica-cli-${version}-linux-amd64.tar.gz";
    hash = "sha256-i2jpimC14pxJgI5J/7qzM+x+Q0FHh0qn0RHvE2WcOrk=";
  };
} ''
  mkdir -p "$out/bin"
  tar -xzf "$src" -C "$out/bin" multica
''
