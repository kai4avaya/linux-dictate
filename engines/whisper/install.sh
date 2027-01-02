#!/usr/bin/env bash
# Downloads a Whisper model and sets up the server's user service, without starting it.
# DICTATE_MODEL_NAME picks the model: tiny.en, base.en, small.en, ...
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
NAME="${DICTATE_MODEL_NAME:-base.en}"
MODEL="$HOME/.local/share/whisper/ggml-$NAME.bin"
CONFIG="$HOME/.config/dictate/env"
for c in curl whisper-server; do command -v "$c" >/dev/null || { echo "missing: $c — install it first (see README)" >&2; exit 1; }; done

mkdir -p "$(dirname "$MODEL")" "$(dirname "$CONFIG")" "$HOME/.config/systemd/user"
if [[ ! -f "$MODEL" ]]; then
  echo "downloading Whisper $NAME model…"
  curl -fL --progress-bar -o "$MODEL.tmp" "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-$NAME.bin"
  mv "$MODEL.tmp" "$MODEL"
fi
touch "$CONFIG"
sed -i '/^DICTATE_MODEL=/d' "$CONFIG"
printf 'DICTATE_MODEL=%s\n' "$MODEL" >> "$CONFIG"
install -m 644 "$HERE/whisper-server.service" "$HOME/.config/systemd/user/"
systemctl --user daemon-reload
systemctl --user try-restart whisper-server.service
