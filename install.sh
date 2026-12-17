#!/usr/bin/env bash
# install.sh — installs dictate for the current user. Safe to re-run.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
MODEL_NAME="${DICTATE_MODEL_NAME:-base.en}"        # tiny.en, base.en, small.en, ...
MODEL_DIR="$HOME/.local/share/whisper"
MODEL="$MODEL_DIR/ggml-$MODEL_NAME.bin"
BIN="$HOME/.local/bin"

need() { command -v "$1" >/dev/null || { echo "missing: $1 — install it first (see README)" >&2; exit 1; }; }
need curl; need whisper-server; need ydotool; need pw-record

mkdir -p "$BIN" "$MODEL_DIR" "$HOME/.config/dictate" "$HOME/.config/systemd/user" "$HOME/.config/autostart"

if [[ ! -f "$MODEL" ]]; then
  echo "downloading $MODEL_NAME model…"
  curl -fL --progress-bar -o "$MODEL" \
    "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-$MODEL_NAME.bin"
fi

install -m 755 "$HERE/bin/dictate" "$HERE/bin/dictate-tray" "$BIN/"
install -m 644 "$HERE/systemd/whisper-server.service" "$HOME/.config/systemd/user/"
install -m 644 "$HERE/autostart/dictate-tray.desktop" "$HOME/.config/autostart/"
printf 'DICTATE_MODEL=%s\n' "$MODEL" > "$HOME/.config/dictate/env"

systemctl --user daemon-reload
systemctl --user enable --now whisper-server.service
systemctl --user enable --now ydotool.service 2>/dev/null || echo "note: enable ydotoold yourself (unit name differs by distro)"

cat <<MSG

Installed. Remaining steps (see README):
  1. Add yourself to the 'input' group for ydotool, then log out and back in.
  2. Bind a key to: $BIN/dictate   (press once to start, again to stop)
  3. Optional tray indicator: run dictate-tray (autostart entry installed).
MSG
