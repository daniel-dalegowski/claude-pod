{ stdenv, lib, makeWrapper, util-linux, xdg-dbus-proxy }:

stdenv.mkDerivation {
  pname = "parrock";
  version = lib.fileContents ../VERSION;
  src = ../.;

  nativeBuildInputs = [ makeWrapper ];

  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall

    datadir="$out/share/parrock"
    mkdir -p "$datadir"
    cp -r Containerfile VERSION agents container-* "$datadir/"

    install -Dm755 parrock "$out/bin/parrock"
    install -Dm644 completions/parrock.bash "$out/share/bash-completion/completions/parrock"
    install -Dm644 completions/_parrock "$out/share/zsh/site-functions/_parrock"
    # Replace the runtime self-location with the fixed Nix store path so
    # 'podman build' finds the Containerfile and COPY sources correctly.
    sed -i "s|^SCRIPT_DIR=.*|SCRIPT_DIR=\"$datadir\"|" "$out/bin/parrock"
    wrapProgram "$out/bin/parrock" --prefix PATH : ${lib.makeBinPath [ util-linux xdg-dbus-proxy ]}

    runHook postInstall
  '';

  meta = with lib; {
    description = "Ephemeral Podman sandbox for a single project directory";
    mainProgram = "parrock";
    platforms = [ "x86_64-linux" "aarch64-linux" ];
  };
}
