{ stdenvNoCC, fetchurl }:

stdenvNoCC.mkDerivation rec {
  pname = "herdr-core";
  version = "0.1.23";
  src = fetchurl {
    url = "https://releases.herdr.dev/core/${version}/herdr-core-linux-${stdenvNoCC.hostPlatform.parsed.cpu.name}.tar.gz";
    sha256 = {
      x86_64-linux = "c2779a183d8dae5183e08a3492b7fcb24e95d5da26386428365a884a9c02066d";
      aarch64-linux = "7ea2d4a3ed1d5b8b93331f72666aabf6e219dc73c1791a84ab4ff4a6ef93483d";
    }.${stdenvNoCC.hostPlatform.system};
  };
  sourceRoot = ".";
  installPhase = ''
    install -Dm755 herdr-core "$out/bin/herdr-core"
    ln -s herdr-core "$out/bin/hc"
  '';
}
