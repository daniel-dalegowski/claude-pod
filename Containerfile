FROM docker.io/library/debian:trixie-slim

# Core tools needed before Node.js setup
RUN apt-get update && apt-get install -y --no-install-recommends \
    bash \
    curl \
    gnupg \
    ca-certificates \
    git \
    build-essential \
    sudo \
    procps \
    less \
    xdg-utils \
    libglib2.0-bin \
    libpulse0 \
    libx11-6 \
    libxext6 \
    libxrender1 \
    libxcursor1 \
    libxfixes3 \
    libxi6 \
    libxrandr2 \
    docker.io \
    docker-cli \
    docker-compose \
    python3-pip \
    python3-venv \
    tmux \
    hx \
    locales \
    unzip \
    fzf \
    tar \
    wget \
    && rm -rf /var/lib/apt/lists/*

RUN sed -i 's/^# *\(en_US.UTF-8\)/\1/' /etc/locale.gen && locale-gen

# Allow pip to install to /usr/local without requiring a virtualenv.
# Debian's PEP 668 "externally managed" guard adds no value in a disposable container.
RUN printf '[global]\nbreak-system-packages = true\n' > /etc/pip.conf

# Install uv (fast Python package/project manager)
RUN pip3 install uv

# Install Node.js LTS via NodeSource
RUN curl -fsSL https://deb.nodesource.com/setup_lts.x | bash - \
    && apt-get install -y nodejs \
    && rm -rf /var/lib/apt/lists/* \
    && npm install -g npm@latest

# Install Claude Code globally (available to all users via /usr/local/bin).
# Unpinned so 'parrock --rebuild' always pulls whatever is currently
# published, including support for newly released models.
# npm 12 blocks install scripts by default; claude and opencode need theirs to set up the native binary.
RUN npm install -g --allow-scripts=@anthropic-ai/claude-code @anthropic-ai/claude-code@latest

# Install opencode, also unpinned; run through the 'oc' and 'ocp' wrappers below.
RUN npm install -g --allow-scripts=opencode-ai opencode-ai@latest

# Install Phala's verifying proxy ('pap'), which 'ocp' runs opencode through.
RUN npm install -g private-ai-proxy@latest

# Install Google's Antigravity CLI ('agy') with its official installer, which verifies
# the download's checksum. Also unpinned. The test fails the build if curl did.
RUN curl -fsSL https://antigravity.google/cli/install.sh | bash -s -- --dir /usr/local/bin \
    && test -x /usr/local/bin/agy

# Install OpenAI's Codex CLI, also unpinned.
RUN npm install -g @openai/codex@latest

# Colorful shell by default: Debian's stock .bashrc ships the colored prompt and
# grep color aliases commented out. Enable them in /etc/skel so useradd copies
# them into the sandbox user's home below. The prompt is recoloured pink/coral to
# match the launch banner, so a pod shell is distinguishable from the host's green/blue.
RUN sed -i -e 's/^#force_color_prompt=yes/force_color_prompt=yes/' \
           -e 's/01;32m/01;38;5;211m/' -e 's/01;34m/01;38;5;173m/' \
           -e 's/^\( *\)#\(alias \(grep\|fgrep\|egrep\|dir\|vdir\)=\)/\1\2/' \
           -e 's/^#\(export GCC_COLORS\)/\1/' \
           /etc/skel/.bashrc

# Create the sandbox user.
# UID 1000 is the most common first-user UID on Linux.
# If your host UID differs, rebuild with: parrock --rebuild
# (The rebuild script passes --build-arg USER_UID=$(id -u) USER_GID=$(id -g))
ARG USER_UID=1000
ARG USER_GID=1000
RUN (getent group "${USER_GID}" > /dev/null 2>&1 || groupadd -g "${USER_GID}" sandbox) \
    && useradd -u "${USER_UID}" -g "${USER_GID}" -m -s /bin/bash sandbox

# Passwordless sudo scoped to package management only.
# Defaults:sandbox !authenticate prevents sudo from prompting for a password for
# commands that are NOT in the allowlist — they are rejected immediately instead
# of asking for a password the sandbox user doesn't have.
RUN printf '%s\n' \
    'Defaults:sandbox !authenticate, passwd_tries=0' \
    'sandbox ALL=(root) NOPASSWD: /usr/bin/apt-get, /usr/bin/apt, /usr/bin/dpkg, /usr/bin/dpkg-reconfigure, /usr/sbin/update-ca-certificates' \
    > /etc/sudoers.d/sandbox-apt \
    && chmod 440 /etc/sudoers.d/sandbox-apt

# xdg-open override: calls xdg-desktop-portal over the mounted D-Bus session so
# CLI OAuth flows (claude auth, gh auth, etc.) open the host browser automatically.
# Placed in /usr/local/bin so it shadows the /usr/bin/xdg-open from xdg-utils.
COPY container-xdg-open /usr/local/bin/xdg-open
RUN chmod +x /usr/local/bin/xdg-open

# BROWSER fallback for tools that exec $BROWSER directly instead of xdg-open
ENV BROWSER=/usr/local/bin/xdg-open

# Prevent Claude Code from auto-updating inside the container
ENV DISABLE_AUTOUPDATER=1

# UTF-8 locale so box-drawing characters and Unicode render correctly
ENV LANG=en_US.UTF-8
ENV LC_ALL=en_US.UTF-8

# SDL2 (and pygame) silently try the native Wayland backend first when
# WAYLAND_DISPLAY is set, but the passthrough lacks xdg-shell so the window
# never surfaces — no error, just invisible. Force X11 (XWayland) which works.
ENV SDL_VIDEODRIVER=x11

# User-level Claude Code context: informs claude about the container's constraints
# so it doesn't need to re-discover them (sudo scope, npm prefix, ephemeral fs, etc.)
RUN mkdir -p /home/sandbox/.claude/agents
COPY container-claude.md /home/sandbox/.claude/CLAUDE.md

# Default agent-orchestration setup: a debugger agent for bugs that survive two
# fix attempts, and an architect agent for design-level problems and anything
# with subtle geometry/numerics/concurrency invariants. The escalation rules
# that route to them live in container-claude.md.
COPY agents/debugger.md /home/sandbox/.claude/agents/debugger.md
COPY agents/architect.md /home/sandbox/.claude/agents/architect.md

# Pre-configure Claude Code for the container: allow all tools, and skip the
# one-time confirmation of --dangerously-skip-permissions so 'cla' starts without it.
# statusLine shows ponytail's mode badge, using a script copied in with the plugin below.
RUN printf '%s\n' \
    '{' \
    '  "skipDangerousModePermissionPrompt": true,' \
    '  "statusLine": {"type": "command", "command": "bash \"/home/sandbox/.claude/ponytail-statusline.sh\""},' \
    '  "permissions": {' \
    '    "allow": ["Bash(*)", "Read", "Edit", "Write", "WebFetch(*)", "WebSearch(*)", "NotebookEdit", "Agent(*)"]' \
    '  }' \
    '}' \
    > /home/sandbox/.claude/settings.json

# Run 'agy' without permission prompts, like 'cla': set in its settings so every way of
# starting it gets this. /workspace is trusted up front, as for Claude Code below.
RUN mkdir -p /home/sandbox/.gemini/antigravity-cli && printf '%s\n' \
    '{' \
    '  "toolPermission": "always-proceed",' \
    '  "allowNonWorkspaceAccess": true,' \
    '  "trustedWorkspaces": ["/workspace"]' \
    '}' \
    > /home/sandbox/.gemini/antigravity-cli/settings.json

# The same for 'codex'. Its own sandbox is off: the container is the sandbox.
RUN mkdir -p /home/sandbox/.codex && printf '%s\n' \
    'approval_policy = "never"' \
    'sandbox_mode = "danger-full-access"' \
    'check_for_update_on_startup = false' \
    '' \
    '[notice]' \
    'hide_full_access_warning = true' \
    '' \
    '[projects."/workspace"]' \
    'trust_level = "trusted"' \
    > /home/sandbox/.codex/config.toml

# Helix (hx) as the default editor, with its high-contrast theme.
# true-color is forced because podman exec does not forward COLORTERM.
RUN mkdir -p /home/sandbox/.config/helix && printf '%s\n' \
    'theme = "dark_high_contrast"' \
    '' \
    '[editor]' \
    'true-color = true' \
    > /home/sandbox/.config/helix/config.toml
ENV EDITOR=hx
ENV VISUAL=hx

# tmux defaults: large scrollback and mouse support
RUN printf '%s\n' \
    'set -g default-terminal "tmux-256color"' \
    'set -g history-limit 100000' \
    'set -g mouse on' \
    > /home/sandbox/.tmux.conf

# npm global installs by sandbox go to ~/.local so 'npm install -g' works without sudo.
# NPM_CONFIG_PREFIX must be set AFTER the root-level 'npm install -g @anthropic-ai/claude-code'
# above, otherwise that install would also land in /home/sandbox/.local.
ENV NPM_CONFIG_PREFIX=/home/sandbox/.local
ENV PATH=/home/sandbox/.local/bin:$PATH
RUN mkdir -p /home/sandbox/.local/bin \
    && chown -R "${USER_UID}:${USER_GID}" /home/sandbox/.local /home/sandbox/.claude /home/sandbox/.config /home/sandbox/.gemini /home/sandbox/.codex /home/sandbox/.tmux.conf

# Default plugin: ponytail (https://github.com/DietrichGebert/ponytail), which
# steers the agent toward the simplest solution that works. Installed as the
# sandbox user so it lands in ~/.claude/plugins and is added to settings.json
# (extraKnownMarketplaces + enabledPlugins). Neither step needs auth.
# Its cost/token band and per-turn cost ledger are disabled: on a flat-rate
# Claude subscription the dollar estimates are meaningless. The .ponytail-band
# flag is what '/ponytail band off' writes; '/ponytail band' turns it back on.
# The plugin refreshes the statusline script each session, but reports it as broken
# if it is missing at the start of the first one.
RUN su - sandbox -c 'claude plugin marketplace add DietrichGebert/ponytail \
    && claude plugin install ponytail@ponytail --scope user \
    && echo "{\"ledger\": \"false\"}" | claude plugin configure ponytail@ponytail --values-stdin \
    && printf off > ~/.claude/.ponytail-band \
    && cp ~/.claude/plugins/marketplaces/ponytail/hooks/ponytail-statusline.sh ~/.claude/'

# Trust /workspace up front: every container starts with a fresh ~/.claude.json, so
# Claude Code would otherwise ask once per container. No settings key does this; the
# trust lives in ~/.claude.json, which the plugin step above may already have created.
RUN su - sandbox -c "node -e '\
const fs = require(\"fs\"), f = process.env.HOME + \"/.claude.json\"; \
const c = fs.existsSync(f) ? JSON.parse(fs.readFileSync(f, \"utf8\")) : {}; \
c.projects ??= {}; \
c.projects[\"/workspace\"] = { ...c.projects[\"/workspace\"], hasTrustDialogAccepted: true }; \
fs.writeFileSync(f, JSON.stringify(c, null, 2));'"

# Short alias for running Claude Code with --dangerously-skip-permissions.
# A wrapper script (not a .bashrc alias) so it works in non-interactive shells too.
RUN printf '%s\n' \
    '#!/bin/bash' \
    'exec claude --dangerously-skip-permissions "$@"' \
    > /usr/local/bin/cla \
    && chmod +x /usr/local/bin/cla

# opencode counterparts of 'cla', each locked to one provider: 'oc' uses OpenRouter,
# 'ocp' uses Phala. OPENCODE_CONFIG_CONTENT outranks a project's opencode.json, so a
# project cannot switch providers or bring back permission prompts. Permissions are set
# there rather than with --auto, which opencode rejects before a subcommand.
# A Phala TEE does not rule out logging, so every ocp model also requests zero data
# retention (zdr), which makes Phala refuse rather than fall back to a logging route.
# container-models.mjs, run further down, adds the model lists and the zdr settings.
# 'ocp' is a script of its own (container-ocp.mjs) because it also runs Phala's proxy.
RUN mkdir -p /usr/local/share/parrock \
    && printf '%s\n' \
    '{' \
    '  "permission": "allow",' \
    '  "autoupdate": false,' \
    '  "enabled_providers": ["openrouter"],' \
    '  "model": "openrouter/z-ai/glm-5.3"' \
    '}' \
    > /usr/local/share/parrock/oc.json \
    && printf '%s\n' \
    '{' \
    '  "permission": "allow",' \
    '  "autoupdate": false,' \
    '  "share": "disabled",' \
    '  "enabled_providers": ["phala"],' \
    '  "model": "phala/z-ai/glm-5.3",' \
    '  "small_model": "phala/z-ai/glm-5.3"' \
    '}' \
    > /usr/local/share/parrock/ocp.json \
    && printf '%s\n' \
    '#!/bin/bash' \
    'export OPENCODE_CONFIG_CONTENT="$(</usr/local/share/parrock/oc.json)"' \
    'export OPENCODE_TUI_CONFIG=/usr/local/share/parrock/oc-tui.json' \
    'exec opencode "$@"' \
    > /usr/local/bin/oc \
    && chmod +x /usr/local/bin/oc
COPY container-ocp.mjs /usr/local/bin/ocp
COPY container-ocp-receipts.tsx /usr/local/share/parrock/ocp-receipts.tsx
COPY container-models-tui.ts /usr/local/share/parrock/models-tui.ts
RUN chmod +x /usr/local/bin/ocp \
    && echo '{ "plugin": ["./ocp-receipts.tsx", "./models-tui.ts"] }' > /usr/local/share/parrock/ocp-tui.json \
    && echo '{ "plugin": ["./models-tui.ts"] }' > /usr/local/share/parrock/oc-tui.json

# Preinstall the plugin package opencode otherwise installs itself on first launch. Its
# built-in installer hogs the process for minutes, and the first prompt hangs until it ends.
RUN su - sandbox -c 'npm install --prefix ~/.config/opencode --no-audit --no-fund \
        "@opencode-ai/plugin@$(opencode --version)" \
    && rm -rf ~/.npm'

# 'models': browse the providers' models and prices (needs fzf). A symlink, so that its
# import of container-usable.mjs resolves next to the real file.
COPY container-browse.mjs /usr/local/share/parrock/container-browse.mjs
RUN chmod +x /usr/local/share/parrock/container-browse.mjs \
    && ln -s /usr/local/share/parrock/container-browse.mjs /usr/local/bin/models

COPY container-usable.mjs container-models.mjs /usr/local/share/parrock/

# Mount point for the project directory
RUN mkdir -p /workspace && chown "${USER_UID}:${USER_GID}" /workspace

# Init script: refresh package lists when the container first starts, then idle.
# /tmp/parrock-ready tells 'parrock -- COMMAND' that the lists are there (or the update failed).
# Bash stays PID 1, rather than exec'ing sleep, because it reaps orphaned processes.
# This runs as the sandbox user (which has NOPASSWD apt-get), so no root needed.
RUN printf '%s\n' \
    '#!/bin/bash' \
    'echo "[parrock] Refreshing package index..."' \
    'sudo apt-get update -qq 2>&1 || echo "[parrock] Warning: apt-get update failed (continuing anyway)"' \
    'echo "[parrock] Ready."' \
    'touch /tmp/parrock-ready' \
    'sleep infinity & wait' \
    > /usr/local/bin/parrock-init \
    && chmod +x /usr/local/bin/parrock-init

# Keep downloaded packages in the shared apt cache volume. The base image's docker-clean
# deletes them after every install and update, even ones another container is about to install.
RUN rm /etc/apt/apt.conf.d/docker-clean \
    && echo 'Binary::apt::APT::Keep-Downloaded-Packages "true";' > /etc/apt/apt.conf.d/keep-packages

# Egress firewall extension point:
# To add a per-session outbound allowlist, place an init-firewall.sh here that
# calls iptables/nftables rules and run the container with --cap-add NET_ADMIN
# --cap-add NET_RAW. Not implemented in v1 — unrestricted egress is acceptable
# for personal use.

# /usr/local is writable by sandbox so non-apt installers (pip, gem, make install,
# cmake --install, curl-based scripts) can drop files there without sudo.
# Placed after all root-level installs to /usr/local above (claude, cla, opencode, etc.).
RUN chown -R "${USER_UID}:${USER_GID}" /usr/local

# Add the models OpenRouter and Phala currently offer to oc.json and ocp.json.
# 'parrock --rebuild' passes a new REBUILD_ID each time, so this step is never cached,
# nor is any step after it. Keep it last.
ARG REBUILD_ID=0
RUN echo "Fetching model lists (${REBUILD_ID})" \
    && node /usr/local/share/parrock/container-models.mjs /usr/local/share/parrock

WORKDIR /workspace
USER sandbox
# PID 1 ignores SIGTERM; skip straight to SIGKILL so --stop is instant.
STOPSIGNAL SIGKILL
CMD ["/usr/local/bin/parrock-init"]
