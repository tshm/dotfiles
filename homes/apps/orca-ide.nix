{ pkgs, ... }:
let
  pname = "orca-ide";
  version = "1.4.314";
  src = pkgs.fetchurl {
    url = "https://github.com/stablyai/orca/releases/download/v${version}/orca-linux.AppImage";
    hash = "sha256-nGJ890IZGFIBM7E7N7eFkHGBDogO/o1tK88+wYzmv68=";
  };
  appimageContents = pkgs.appimageTools.extract { inherit pname version src; };
in pkgs.appimageTools.wrapType2 {
  inherit pname version src;

  nativeBuildInputs = [ pkgs.makeWrapper ];
  extraInstallCommands = ''
    # Electron cannot auto-detect GNOME Keyring under Mango.
    wrapProgram "$out/bin/orca-ide" --add-flags --password-store=gnome-libsecret
    install -Dm644 ${appimageContents}/orca-ide.desktop "$out/share/applications/orca-ide.desktop"
    substituteInPlace "$out/share/applications/orca-ide.desktop" \
      --replace-fail 'Exec=AppRun' "Exec=$out/bin/orca-ide"
    cp -r ${appimageContents}/usr/share/icons "$out/share/"
  '';

  dieWithParent = false;

  meta = {
    description = "Desktop workspace for coding agents and Git worktrees";
    homepage = "https://orca.dev/";
    mainProgram = pname;
    platforms = [ "x86_64-linux" ];
  };
}
