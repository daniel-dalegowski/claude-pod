# claude-pod

<p align="center">
  <img src="assets/logo.svg" alt="claude-pod" width="600">
</p>

A disposable [Podman](https://podman.io/) sandbox scoped to one project directory, for running Claude Code with `--dangerously-skip-permissions` without exposing your home directory or the rest of the host.

- **One container per project.** The project is mounted at `/workspace`, and nothing else from your home directory is visible.
- **Lasts the whole session.** Closing a shell doesn't stop it, and any number of terminals can attach at once. Only `claude-pod --down` ends it.
- **Throwaway.** Everything outside `/workspace` is gone when the container stops.

## Quick start

```sh
claude-pod          # shell in the current project (builds the image on first run)
cla                 # inside: claude --dangerously-skip-permissions
claude-pod --down   # end the session
```

## Install

Requirements: rootless Podman. Optional: `xdg-dbus-proxy`, so OAuth logins open your host browser (without it, the URL is printed for you to open). Wayland or X11 only if you want GUI passthrough; headless use works without either.

**NixOS / home-manager:** import the module by path. It isn't a flake.

```nix
imports = [ /path/to/claude-pod/nix/module.nix ];
programs.claude-pod.enable = true;
# programs.claude-pod.package = ...;   # optional override, e.g. a fork
```

**Debian/Ubuntu and other distros:** `sudo apt install podman xdg-dbus-proxy`, then symlink the script onto your `$PATH` from a checkout of this repo. The script finds its `Containerfile` and the other files it needs through the symlink.

```sh
ln -s "$PWD/claude-pod" ~/.local/bin/claude-pod
```

## Usage

| Command | Effect |
|---|---|
| `claude-pod [DIR]` / `--path DIR` | Start or attach a shell. Defaults to the current directory. |
| `claude-pod --docker` | Start with the host Podman/Docker socket mounted, so `docker` works inside. **Unsafe**, see [Security limits](#security-limits). Only applies when the container starts; `--down` first to switch. |
| `claude-pod -- CMD ...` | Run one command in the container and return. The container keeps running. |
| `claude-pod --down` / `--stop` | Stop and remove this project's container |
| `claude-pod --fix-dns` | Copy the host's current `/etc/resolv.conf` into the container (after switching wifi, hotspot or VPN) |
| `claude-pod --list` | List running claude-pod containers |
| `claude-pod --prune` | Stop all claude-pod containers |
| `claude-pod --rebuild` | Rebuild the image, reusing cached layers |
| `claude-pod --rebuild --no-cache` | Rebuild from scratch: latest Claude Code, plugins and Debian updates |
| `claude-pod --version` / `--help` | Print the version or the help text |

The container name is a hash of the project path, so `--down` and `--fix-dns` must run from the same directory, or with the same `--path`, that started the container.

Example: `claude-pod -- cla -p "fix the bug"`

### Rebuilding

The image builds automatically on first run. After editing the `Containerfile`, or to pick up a new Claude Code release, run `--rebuild` (add `--no-cache` for the latest of everything). Running containers keep the old image until they are stopped. With home-manager, run `home-manager switch` before rebuilding so it uses your edited files.

## What's in the container

**Base:** Debian trixie, so a project's own install instructions work unchanged.

**Tools:** bash, git, curl, wget, unzip, build-essential, tmux, Helix editor (`hx`, high-contrast theme, default `$EDITOR`), Node.js LTS, Python 3 with pip, venv and uv, docker CLI and docker-compose.

**Claude Code:**
- `claude`, plus `cla`, a shortcut for `claude --dangerously-skip-permissions`
- All tools pre-allowed in `~/.claude/settings.json`; auto-update off (rebuild the image to update)
- `~/.claude/CLAUDE.md` describes the container to the agent, including escalation rules for its `debugger` and `architect` subagents
- [ponytail](https://github.com/DietrichGebert/ponytail) plugin, which steers the agent toward the simplest working solution. Its cost band and cost ledger are off because they mean nothing on a flat-rate subscription.
- `ANTHROPIC_API_KEY` passed in from the host if it is set. Without it, OAuth login opens in the host browser.
- A launch banner when you open a shell. `CLAUDE_POD_QUIET=1` hides it; `NO_COLOR` drops its colour.

**Installing packages:**
- `sudo` without a password, limited to `apt-get`, `apt`, `dpkg` and `update-ca-certificates`
- `/usr/local` and `npm install -g` are writable without sudo: pip, gem, `make install`, curl installers and so on
- A shared apt cache volume, so packages download only once across sessions

**Host integration:**
- Host networking: a port bound inside the container is reachable on the host at the same number
- Display: Wayland and X11/XWayland (SDL is set to X11), GPU via `/dev/dri`, PulseAudio/PipeWire audio
- D-Bus, filtered by `xdg-dbus-proxy` to the desktop portals only: `xdg-open` and `$BROWSER` open URLs in the host browser, for OAuth flows. Notifications, the keyring and other session services are not reachable.
- Docker, only with `--docker`: the host Podman socket, or the Docker socket, is mounted at `/var/run/docker.sock`, so `docker` and `docker compose` start sibling containers on the host

## Security limits

The sandbox keeps the agent away from your **filesystem**: no home directory, SSH keys or other projects. It is meant to prevent accidents when a trusted model works on your own code. It is **not** a security boundary against malicious input:

- **Container socket:** with `--docker`, anything inside the container can start a container that mounts any host path. That defeats the filesystem isolation, so use it only when you need Docker. It is off by default.
- **Network:** host networking and unrestricted outbound traffic, so data can be sent anywhere. There is no egress firewall yet; the `Containerfile` notes where one would go.
- **Shared kernel:** this is a container, not a VM.
- **Display passthrough** exposes more of the host to whatever runs inside: X11 clients can read keystrokes from, and send them to, other X11 windows. D-Bus is limited to the desktop portals, so the agent can ask the host to open URLs but not run host commands through the session bus.

## Prior work

- [trekhleb/claude-pod](https://github.com/trekhleb/claude-pod): the same idea with Docker, compatible with more setups
- [EvanCarroll/claude-podman](https://github.com/EvanCarroll/claude-podman): rootless Podman, narrower scope

This project adds a home-manager module, GUI, GPU and audio passthrough, host-browser OAuth over D-Bus, and sessions that survive closing a shell.
