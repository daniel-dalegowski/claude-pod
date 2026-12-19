#!/usr/bin/env bash
# Builds parrock.deb in the repo root. Needs only dpkg-deb.
set -euo pipefail
cd "$(dirname "$0")/.."
root="$(mktemp -d)"
trap 'rm -rf "$root"' EXIT

data="$root/usr/share/parrock"
mkdir -p "$data" "$root/usr/bin" "$root/DEBIAN"
cp -r parrock Containerfile VERSION agents container-* "$data/"
# parrock finds its files through the symlink.
ln -s ../share/parrock/parrock "$root/usr/bin/parrock"
install -Dm644 completions/parrock.bash "$root/usr/share/bash-completion/completions/parrock"
install -Dm644 completions/_parrock "$root/usr/share/zsh/vendor-completions/_parrock"
install -Dm644 LICENSE "$root/usr/share/doc/parrock/copyright"

cat > "$root/DEBIAN/control" <<EOF
Package: parrock
Version: $(<VERSION)
Architecture: all
Maintainer: Daniel Dalegowski <daniel-dalegowski@users.noreply.github.com>
Section: utils
Priority: optional
Homepage: https://github.com/daniel-dalegowski/parrock
Depends: podman, uidmap
Recommends: xdg-dbus-proxy, bash-completion, passt | slirp4netns
Description: disposable Podman sandbox for coding agents
 Opens a container for the current project, with Claude Code, OpenCode, Codex
 and Antigravity CLI installed and nothing else from your home directory.
EOF

# The builder's umask must not decide who can read the installed files.
chmod -R u=rwX,go=rX "$root"
dpkg-deb --root-owner-group --build "$root" parrock.deb
