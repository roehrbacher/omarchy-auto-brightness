#!/bin/bash
# Offscreen software render of Panel.qml. Never a GPU quickshell.
# Usage: tests/render_popup/run.sh [outdir]
set -euo pipefail
ulimit -c 0
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
out=${1:-"$here/out"}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/shell/plugin" "$out"
ln -s /usr/share/omarchy/shell/Commons "$tmp/shell/Commons"
ln -s /usr/share/omarchy/shell/Ui "$tmp/shell/Ui"
cp "$here/shell.qml" "$tmp/shell/shell.qml"
cp "$root/Panel.qml" "$root/HeroLines.js" "$root/manifest.json" "$tmp/shell/plugin/"
python3 "$here/inject_stub.py" "$tmp/shell/plugin/Panel.qml"
mkdir -p "$tmp/xdg/config" "$tmp/xdg/state" "$tmp/xdg/run" "$tmp/xdg/data"
export XDG_CONFIG_HOME="$tmp/xdg/config"
export XDG_STATE_HOME="$tmp/xdg/state"
export XDG_RUNTIME_DIR="$tmp/xdg/run"
export XDG_DATA_HOME="$tmp/xdg/data"
export OUTDIR="$out"
export OMARCHY_PATH=/usr/share/omarchy
export QT_QPA_PLATFORM=offscreen
export QT_QUICK_BACKEND=software
unset WAYLAND_DISPLAY
# Do not use -n against the live shell path. This config path is unique.
setsid timeout -s KILL 25 quickshell -p "$tmp/shell" > "$tmp/out" 2>&1 || true
grep -E 'SHOT |IMG_|RENDER_|ERR |Error|error:|TypeError|ReferenceError|Unable' "$tmp/out" | grep -v 'qt.qpa' || true
if ! grep -q 'RENDER_OK' "$tmp/out"; then
  echo "RENDER_FAIL; log:" >&2
  cat "$tmp/out" >&2
  exit 1
fi
echo "OUT $out"
