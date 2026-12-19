{ stdenv, lib, makeWrapper, xdg-dbus-proxy }:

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
    install -Dm644 Containerfile       "$datadir/Containerfile"
    install -Dm644 container-xdg-open  "$datadir/container-xdg-open"
    install -Dm644 container-models.mjs "$datadir/container-models.mjs"
    install -Dm644 container-usable.mjs "$datadir/container-usable.mjs"
    install -Dm644 container-browse.mjs "$datadir/container-browse.mjs"
    install -Dm644 container-models-tui.ts "$datadir/container-models-tui.ts"
    install -Dm644 container-ocp.mjs   "$datadir/container-ocp.mjs"
    install -Dm644 container-ocp-receipts.tsx "$datadir/container-ocp-receipts.tsx"
    install -Dm644 container-claude.md "$datadir/container-claude.md"
    install -Dm644 VERSION             "$datadir/VERSION"
    install -Dm644 agents/debugger.md  "$datadir/agents/debugger.md"
    install -Dm644 agents/architect.md "$datadir/agents/architect.md"

    install -Dm755 parrock "$out/bin/parrock"
    install -Dm644 completions/parrock.bash "$out/share/bash-completion/completions/parrock"
    install -Dm644 completions/_parrock "$out/share/zsh/site-functions/_parrock"
    # Replace the runtime self-location with the fixed Nix store path so
    # 'podman build' finds the Containerfile and COPY sources correctly.
    sed -i "s|^SCRIPT_DIR=.*|SCRIPT_DIR=\"$datadir\"|" "$out/bin/parrock"
    wrapProgram "$out/bin/parrock" --prefix PATH : ${lib.makeBinPath [ xdg-dbus-proxy ]}

    runHook postInstall
  '';

  meta = with lib; {
    description = "Ephemeral Podman sandbox for a single project directory";
    mainProgram = "parrock";
    platforms = [ "x86_64-linux" "aarch64-linux" ];
  };
}
