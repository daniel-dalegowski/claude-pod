#!/usr/bin/env bash
# Two simultaneous starts must give one container with a live D-Bus proxy, and leave the lock free.
# Uses a fake podman and a fake xdg-dbus-proxy; needs no real containers.
set -euo pipefail
parrock="$(readlink -f "${1:-"$(dirname "$0")/../parrock"}")"
T="$(mktemp -d)"
trap 'pkill -f "fake-daemon $T" || true; rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/home" "$T/run" "$T/project"

cat > "$T/bin/podman" <<'EOF'
#!/usr/bin/env bash
# $T/state holds the container's state; no file means no container.
state="$(cat "$T/state" 2>/dev/null)"
case "$1 ${2:-}" in
    "image inspect") cat "$T/image-version" ;;
    "inspect --format")
        sleep 0.3  # widen the gap between the check and the start
        [[ -n "$state" ]] || exit 1
        if [[ "$state" == running ]]; then echo true; else echo false; fi ;;
    "container exists") [[ -n "$state" ]] ;;
    "rm "*) [[ -n "$state" && "$state" != running && "$state" != paused ]] && rm "$T/state" ;;
    "stop "*) rm "$T/state" ;;
    "run "*)
        echo run >> "$T/runs"
        ( set -C; echo running > "$T/state" ) 2>/dev/null || { echo "name already in use" >&2; exit 125; }
        # Like conmon: outlives this command and keeps every fd it inherited.
        setsid bash -c 'sleep 60; :' "fake-daemon $T" </dev/null >/dev/null 2>&1 & ;;
esac
EOF
cat > "$T/bin/xdg-dbus-proxy" <<'EOF'
#!/usr/bin/env bash
exec python3 -c 'import os, socket, sys, time
os.chdir(os.path.dirname(sys.argv[1]))
s = socket.socket(socket.AF_UNIX); s.bind("bus"); time.sleep(60)' "$2" "fake-daemon $T"
EOF
chmod +x "$T/bin/"*

cp "$(dirname "$parrock")/VERSION" "$T/image-version"
export T HOME="$T/home" XDG_RUNTIME_DIR="$T/run" PATH="$T/bin:$PATH" DBUS_SESSION_BUS_ADDRESS=unix:path=/fake
unset DISPLAY WAYLAND_DISPLAY
fail() { echo "FAIL: $1" >&2; exit 1; }
start() { timeout 20 "$parrock" --path "$T/project" "$@"; }
proxy_alive() { kill -0 "$(cat "$T"/run/parrock/*/pid)" 2>/dev/null && [[ -S "$(echo "$T"/run/parrock/*/bus)" ]]; }
lock_free() { flock -n "$(echo "$T"/home/.local/state/parrock/*.lock)" true; }

start -- true & a=$!
start -- true & b=$!
wait "$a" || fail "first start failed"
wait "$b" || fail "second start failed"
[[ "$(wc -l < "$T/runs")" == 1 ]] || fail "podman run was called more than once"
proxy_alive || fail "the proxy was killed"
lock_free || fail "a background process still holds the lock"

echo paused > "$T/state"
if start -- true; then fail "started over a paused container"; fi
[[ "$(cat "$T/state")" == paused ]] || fail "the paused container was removed"
proxy_alive || fail "the paused container lost its proxy"

echo exited > "$T/state"
start -- true || fail "a stopped leftover blocked the start"

warned() { [[ "$(start -- true 2>&1)" == *"parrock --rebuild"* ]]; }
if warned; then fail "warned about an image of this version"; fi
echo 0.0.1 > "$T/image-version"
warned || fail "no warning about an image of another version"
echo > "$T/image-version"
warned || fail "no warning about an image without a version"

start --down
[[ ! -e "$T/state" ]] || fail "--down left the container"
lock_free || fail "the lock is held after --down"
echo "ok"
