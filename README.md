# parrock

<p align="center">
  <img src="assets/logo.svg" alt="parrock" width="468">
</p>

<p align="center">
  <a href="https://github.com/daniel-dalegowski/parrock/actions/workflows/debian-install.yml"><img src="https://github.com/daniel-dalegowski/parrock/actions/workflows/debian-install.yml/badge.svg?branch=master" alt="Debian install test status"></a>
  <a href="https://github.com/daniel-dalegowski/parrock/tags"><img src="https://img.shields.io/github/v/tag/daniel-dalegowski/parrock?color=ff87af" alt="Latest version"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-af87ff" alt="License: MIT"></a>
  <img src="https://img.shields.io/badge/Linux-rootless%20Podman-5fd7ff" alt="Runs on Linux with rootless Podman">
</p>

*parrock*: the Old English word behind "paddock", a fenced field to run loose in.

Run coding agents without permission prompts, and without giving them your whole computer. `parrock` opens a disposable [Podman](https://podman.io/) container for the current project, with Claude Code, OpenCode, Codex and Antigravity CLI already installed.

<p align="center">
  <img src="assets/demo.gif" alt="Terminal recording: parrock opens a container with no SSH keys inside, ocp starts OpenCode, /models-browser picks a DeepSeek model, and the agent fixes a failing test" width="800">
</p>

- **Isolated by default.** The agent sees your project at `/workspace` and nothing else from your home directory: no SSH keys, no other projects. Everything outside `/workspace` vanishes when the container stops, apart from a shared package cache. This guards against accidents, not malicious code; see [Security limits](#security-limits).
- **Convenient.** One command starts a container or attaches to the running one, from any number of terminals. It keeps running when you close a shell, until `parrock --down`. Logins open in your host browser, and dev servers are reachable at the usual `localhost` port.
- **More private inference when you want it.** `ocp` runs OpenCode on models served through Phala. It verifies Phala's secure-hardware gateway before sending any prompts, and requests zero data retention on every model call. See [Private inference with Phala](#private-inference-with-phala).
- **A model browser inside OpenCode.** Type `/models-browser` to compare models by price, context size and more, then pick one without leaving your session. See [Model browser](#model-browser).

## Quick start

```sh
parrock             # the current folder is mounted at /workspace 
cla                 # runs `claude --dangerously-skip-permissions`
oc                  # or OpenCode with OpenRouter, also without prompts
ocp                 # or OpenCode with Phala, for more private inference
models              # browse the models oc and ocp can use, with prices
agy                 # or Google's Antigravity CLI, also without prompts
codex               # or OpenAI's Codex, also without prompts
parrock --down      # end the session after exiting the container
```

## Install

Requirements: rootless Podman. Optional: `xdg-dbus-proxy`, so OAuth logins open your host browser (without it, the URL is printed for you to open). Wayland or X11 only if you want GUI passthrough; headless use works without either.

**NixOS / home-manager:** import the module by path.

```nix
imports = [ /path/to/parrock/nix/module.nix ];
programs.parrock.enable = true;
```

**Debian/Ubuntu:** install the `.deb` from the [latest release](https://github.com/daniel-dalegowski/parrock/releases/latest). It brings in the packages parrock needs, and tab completion for bash and zsh.

```sh
curl -LO https://github.com/daniel-dalegowski/parrock/releases/latest/download/parrock.deb
sudo apt install ./parrock.deb
```

To update, run the same two commands, then `parrock --rebuild`. If you used to symlink `parrock` from a checkout, remove that symlink, and any for tab completion, or they will be used instead. To build the package yourself, run `./deb/build.sh` in a checkout.

**Other distros:** install `podman` and `xdg-dbus-proxy`, then symlink the script onto your `$PATH` from a checkout of this repo. The script should find its `Containerfile` and the other files it needs through the symlink.

```sh
ln -s "$PWD/parrock" ~/.local/bin/parrock
```

**Tab completion** for bash and zsh: options can be typed without dashes, so `parrock d<Tab>` gives `parrock --down`. The `.deb` includes it, and so does the home-manager package if home-manager manages your shell. Otherwise, from the checkout:

```sh
# bash (needs the bash-completion package)
mkdir -p ~/.local/share/bash-completion/completions
ln -s "$PWD/completions/parrock.bash" ~/.local/share/bash-completion/completions/parrock
# zsh: add to ~/.zshrc, before compinit
fpath+=(/path/to/parrock/completions)
```

## Usage

| Command | Effect |
|---|---|
| `parrock [DIR]` / `--path DIR` | Start or attach a shell. Defaults to the current directory. |
| `parrock --docker` | Start with the host Podman/Docker socket mounted, so `docker` works inside. **Unsafe**, see [Security limits](#security-limits). Only applies when the container starts; `--down` first to switch. |
| `parrock -- CMD ...` | Run one command in the container and return. The container keeps running. |
| `parrock --down` / `--stop` | Stop and remove this project's container |
| `parrock --fix-dns` | Copy the host's current `/etc/resolv.conf` into the container (after switching wifi, hotspot or VPN) |
| `parrock --list` | List running parrock containers |
| `parrock --prune` | Stop all parrock containers |
| `parrock --rebuild` | Rebuild the image, reusing cached layers but fetching the current OpenRouter and Phala model lists |
| `parrock --rebuild --no-cache` | Rebuild from scratch: latest Claude Code, OpenCode, Antigravity CLI, Codex, plugins and Debian updates |
| `parrock --version` / `--help` | Print the version or the help text |

The container name is a hash of the project path, so `--down` and `--fix-dns` must run from the same directory, or with the same `--path`, that started the container.

Example: `parrock -- cla -p "fix the bug"`

### Rebuilding

The image builds automatically on first run. If you edit the `Containerfile` or want to pick up a new Claude Code or Ponytail release, run `--rebuild` (add `--no-cache` for the latest of everything). After an update, parrock warns at launch until you rebuild. Running containers keep the old image until they are stopped and rebuilt. With home-manager, run `home-manager switch` or otherwise rebuild the system before rebuilding parrock so it uses your edited files.

## Private inference with Phala

`oc` and `ocp` are both OpenCode: `oc` uses OpenRouter, and `ocp` uses Phala, for work you would rather keep more private. Export `PHALA_AI_API_KEY` on the host before the container starts, then run `ocp`.

- **Verified connection:** `ocp` runs OpenCode through Phala's [Private AI Proxy](https://docs.phala.com/phala-cloud/confidential-ai/agents/private-ai-proxy), which verifies the attestation of Phala's gateway and pins the connection to it. If that fails, `ocp` does not start. The proxy accepts any genuine gateway build rather than a list of reviewed ones.
- **Signed receipts:** The proxy also checks the signed receipt of each response, but only after delivery, so a bad one is a warning, not a block. A live count beside the prompt turns red and a message pops up if there is a problem, and `ocp` prints a summary when you exit.
- **Zero data retention:** `ocp` requests zero data retention on every model call and turns session sharing off. A model with no zero-retention route refuses requests.

<p align="center">
  <img src="assets/ocp-receipts-verified.png" alt="An ocp session using GLM-5.3 through Phala, with a green check and the text receipts: 3 verified beside the prompt" width="691">
  <br>
  <em>The receipt count beside the prompt, after three verified responses.</em>
</p>

What this does not cover:

- Phala routes some models to other hosts, such as Chutes, NEAR AI and Tinfoil. Retention is provider policy, not something the TEE proves. Commands and web fetches the agent runs use the normal internet.
- These checks guard the path to Phala, not the container itself: anything running inside it, such as an agent, can change `ocp` or OpenCode, and it can already read the project.

## Model browser

Inside `oc` or `ocp`, `/models-browser` opens a full-screen list of the models your provider offers, with list prices, context size and details. Enter opens OpenCode's model picker with your choice highlighted; Enter again selects it.

From the shell, `models` opens the same browser for both providers. For Phala models it also shows the hosts serving each one. Tab switches between OpenRouter and Phala; click a column title, or press its `alt` key, to sort by it. Enter prints the id: `oc -m "$(models)"`, or `ocp -m "$(models --phala)"`. `models --list glm` prints a plain table.

<p align="center">
  <img src="assets/parrock-models-browser.png" alt="The model browser on its OpenRouter tab, searching for deep: a sortable table of prices, context size and date added, above a details panel for the selected model" width="700">
</p>

## Included by default in the container

**Base image:** Debian trixie.

**Tools:** bash, git, curl, wget, unzip, build-essential, tmux, Helix editor (`hx`, high-contrast theme, default `$EDITOR`), Node.js LTS, Python 3 with pip, venv and uv. Docker CLI and docker-compose are available if the --docker flag was supplied.

**Claude Code:**
- `claude`, plus `cla`, a shortcut for `claude --dangerously-skip-permissions`
- All tools pre-allowed in `~/.claude/settings.json`; auto-update off (rebuild the image to update Claude Code)
- `~/.claude/CLAUDE.md` describes the container to the agent and includes escalation rules for its `debugger` and `architect` subagents--these employ more expensive models.
- [ponytail](https://github.com/DietrichGebert/ponytail) plugin, which steers the agent toward the simplest working solution. Its cost band and cost ledger are off because they mean nothing on a flat-rate subscription; its status-line badge shows the active mode.
- `ANTHROPIC_API_KEY` passed in from the host if it is set. Without it, OAuth login opens in the host browser.
- Opening a shell clears the screen and shows a launch banner with the main commands. `PARROCK_QUIET=1` turns both off; `NO_COLOR` drops the color.

**Antigravity CLI:**
- `agy`, Google's coding agent. It runs without permission prompts, set in `~/.gemini/antigravity-cli/settings.json`.
- Sign in with `agy login`, or `agy login --no-browser` to paste a code. The sign-in is not kept after `parrock --down`.

**Codex:**
- `codex`, set in `~/.codex/config.toml` to never ask and to run without its own sandbox.
- Sign in with ChatGPT in the host browser, or with a key: `printenv OPENAI_API_KEY | codex login --with-api-key`. The sign-in is not kept after `parrock --down`.

**OpenCode:**
- `oc` uses OpenRouter and `ocp` uses Phala. Both approve every tool call without asking and default to GLM 5.3 (`-m` picks another model). Arguments pass through: `oc run "fix the bug"`.
- Both offer only the tool-capable text models their provider listed when the image was built, so no image, audio or video generators; `parrock --rebuild` refreshes the lists.
- Export `OPENROUTER_API_KEY` and/or `PHALA_AI_API_KEY` on the host before the container starts. For a running container, `parrock --down` first.
- `oc` and `ocp` show no cost estimate, because it would not be what you were billed; check the provider's dashboard.
- Each command is locked to its provider, even if the project's `opencode.json` names another. Plain `opencode` is not.

**Installing packages:**
- `sudo` without a password, limited to `apt-get`, `apt`, `dpkg` and `update-ca-certificates`
- `/usr/local` and `npm install -g` are writable without sudo: pip, gem, `make install`, curl installers and so on
- A shared apt cache volume, so packages download only once across sessions

**Host integration:**
- Host networking: a port bound inside the container is reachable on the host at the same number
- Display: Wayland and X11/XWayland (SDL is set to X11), GPU via `/dev/dri`, PulseAudio/PipeWire audio
- D-Bus, filtered by `xdg-dbus-proxy` to the OpenURI portal only: `xdg-open` and `$BROWSER` open URLs in the host browser, for OAuth flows. Other portals, notifications, the keyring and other session services are not reachable.
- Docker, only with `--docker`: the host Podman socket, or the Docker socket, is mounted at `/var/run/docker.sock`, so `docker` and `docker compose` start sibling containers on the host

## Security limits

The sandbox keeps the agent away from your **filesystem**: no home directory, SSH keys or other projects. It is meant to prevent accidents when a trusted model works on your own code. It is **not** a security boundary against malicious input:

- **Container socket:** with `--docker`, anything inside the container can start a container that mounts any host path. That defeats the filesystem isolation, so use it only when you need Docker. It is off by default.
- **Network:** host networking and unrestricted outbound traffic, so data can be sent anywhere. Services listening only on the host's `localhost`, such as a development database, are reachable from the container too. There is no egress firewall yet; the `Containerfile` notes where one would go.
- **API keys:** forwarded keys are readable by anything running in the container. Use dedicated keys with a spending limit.
- **Shared kernel:** this is a container, not a VM.
- **Display passthrough** exposes more of the host to whatever runs inside: X11 clients can read keystrokes from, and send them to, other X11 windows. D-Bus is limited to the OpenURI portal, so the agent can ask the host to open URLs but not run host commands through the session bus.
- **Audio passthrough:** the audio socket is not playback-only, so programs in the container may be able to record from your microphone.

## Prior work

- [trekhleb/claude-pod](https://github.com/trekhleb/claude-pod): the same idea with Docker, compatible with more setups
- [EvanCarroll/claude-podman](https://github.com/EvanCarroll/claude-podman): rootless Podman, narrower scope

This project adds a home-manager module, GUI, GPU and audio passthrough, host-browser OAuth over D-Bus, and sessions that survive closing a shell.
