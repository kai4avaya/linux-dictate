#!/usr/bin/env bash
# install.sh [ENGINE...] — installs dictate and the given engines (default: tinyasr) for the current
# user. Safe to re-run.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
BIN="$HOME/.local/bin"
ENGINES="$HOME/.local/share/dictate/engines"
[[ $# -gt 0 ]] || set -- tinyasr

need() { command -v "$1" >/dev/null || { echo "missing: $1 — install it first (see README)" >&2; exit 1; }; }
need ydotool; need pw-record
for name in "$@"; do
  [[ -f "$HERE/engines/$name/engine" ]] || { echo "no engine \"$name\" in $HERE/engines" >&2; exit 1; }
done

mkdir -p "$BIN" "$HOME/.config/dictate" "$HOME/.config/autostart"
for name in "$@"; do
  mkdir -p "$ENGINES/$name"
  if [[ -f "$HERE/engines/$name/install.sh" ]]; then
    bash "$HERE/engines/$name/install.sh" "$ENGINES/$name"
  fi
  install -m 755 "$HERE/engines/$name/engine" "$ENGINES/$name/"
done
install -m 755 "$HERE/bin/dictate" "$HERE/bin/dictate-tray" "$BIN/"
install -m 644 "$HERE/autostart/dictate-tray.desktop" "$HOME/.config/autostart/"
systemctl --user enable --now ydotool.service 2>/dev/null || echo "note: enable ydotoold yourself (unit name differs by distro)"

echo
echo "Installed engines (switch with: dictate --use NAME):"
"$BIN/dictate" --engines
cat <<MSG

Remaining steps (see README):
  1. Add yourself to the 'input' group for ydotool, then log out and back in.
  2. Bind a key to: $BIN/dictate   (press once to start, again to stop)
  3. Optional tray indicator: run dictate-tray (autostart entry installed).
MSG
