#!/usr/bin/env bash
# install.sh — installs dictate for the current user. Safe to re-run.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
TINYASR_REPO="https://github.com/dkaraush/tinyasr.git"
TINYASR_REV="c2e03f26442ab2e4b9e14c3919a85eede2f86d84"
TINYASR_DIR="$HOME/.local/share/tinyasr"
MODEL_NAME="${DICTATE_MODEL_NAME:-base.en}"        # Whisper fallback: tiny.en, base.en, small.en, ...
MODEL_DIR="$HOME/.local/share/whisper"
MODEL="$MODEL_DIR/ggml-$MODEL_NAME.bin"
BIN="$HOME/.local/bin"

need() { command -v "$1" >/dev/null || { echo "missing: $1 — install it first (see README)" >&2; exit 1; }; }
need git; need cargo; need ydotool; need pw-record

mkdir -p "$BIN" "$TINYASR_DIR" "$HOME/.config/dictate" "$HOME/.config/systemd/user" "$HOME/.config/autostart"

# Only the library source and the English model: the whole repository is over 1 GB.
SRC="$HERE/engine/vendor/tinyasr"
if [[ "$(git -C "$SRC" rev-parse HEAD 2>/dev/null)" != "$TINYASR_REV" ]]; then
  echo "downloading tinyasr…"
  rm -rf "$SRC"
  git init -q "$SRC"
  git -C "$SRC" remote add origin "$TINYASR_REPO"
  git -C "$SRC" sparse-checkout set --no-cone /Cargo.toml /README.md /LICENSE /src \
    /models/en-ru-uk.tzf.gz /models/silero_vad.onnx.gz
  git -C "$SRC" fetch -q --depth 1 --filter=blob:none origin "$TINYASR_REV"
  git -C "$SRC" checkout -q --detach "$TINYASR_REV"
fi
for f in en-ru-uk.tzf silero_vad.onnx; do
  gzip -dc "$SRC/models/$f.gz" > "$TINYASR_DIR/$f.tmp"
  mv "$TINYASR_DIR/$f.tmp" "$TINYASR_DIR/$f"
done
cargo build --release --locked --manifest-path "$HERE/engine/Cargo.toml"

install -m 755 "$HERE/bin/dictate" "$HERE/bin/dictate-tray" "$HERE/engine/target/release/dictate-stream" "$BIN/"
install -m 644 "$HERE/autostart/dictate-tray.desktop" "$HOME/.config/autostart/"

# Optional fallback engine: set up but not started; `dictate --use whisper` starts it.
if command -v whisper-server >/dev/null; then
  mkdir -p "$MODEL_DIR"
  if [[ ! -f "$MODEL" ]]; then
    echo "downloading Whisper $MODEL_NAME model…"
    curl -fL --progress-bar -o "$MODEL" \
      "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-$MODEL_NAME.bin"
  fi
  install -m 644 "$HERE/systemd/whisper-server.service" "$HOME/.config/systemd/user/"
  ENV_FILE="$HOME/.config/dictate/env"
  touch "$ENV_FILE"
  sed -i '/^DICTATE_MODEL=/d' "$ENV_FILE"
  printf 'DICTATE_MODEL=%s\n' "$MODEL" >> "$ENV_FILE"
  systemctl --user daemon-reload
fi
systemctl --user enable --now ydotool.service 2>/dev/null || echo "note: enable ydotoold yourself (unit name differs by distro)"

cat <<MSG

Installed. Remaining steps (see README):
  1. Add yourself to the 'input' group for ydotool, then log out and back in.
  2. Bind a key to: $BIN/dictate   (press once to start, again to stop)
  3. Optional tray indicator: run dictate-tray (autostart entry installed).
MSG
