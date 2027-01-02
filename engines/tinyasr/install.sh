#!/usr/bin/env bash
# Builds dictate-stream into $1 (the installed engine folder) and unpacks the English model.
set -euo pipefail
DEST="$1"
HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="https://github.com/dkaraush/tinyasr.git"
REV="c2e03f26442ab2e4b9e14c3919a85eede2f86d84"
DATA="$HOME/.local/share/tinyasr"
for c in git cargo; do command -v "$c" >/dev/null || { echo "missing: $c — install it first (see README)" >&2; exit 1; }; done

# Only the library source and the English model: the whole repository is over 1 GB.
SRC="$HERE/vendor/tinyasr"
if [[ ! -d "$SRC/.git" || "$(git -C "$SRC" rev-parse HEAD 2>/dev/null)" != "$REV" ]]; then
  echo "downloading tinyasr…"
  mkdir -p "$SRC"
  [[ -d "$SRC/.git" ]] || { git init -q "$SRC"; git -C "$SRC" remote add origin "$REPO"; }
  git -C "$SRC" sparse-checkout set --no-cone /Cargo.toml /README.md /LICENSE /src \
    /models/en-ru-uk.tzf.gz /models/silero_vad.onnx.gz
  git -C "$SRC" fetch -q --depth 1 --filter=blob:none origin "$REV"
  git -C "$SRC" checkout -q --detach "$REV"
fi
mkdir -p "$DATA"
for f in en-ru-uk.tzf silero_vad.onnx; do
  gzip -dc "$SRC/models/$f.gz" > "$DATA/$f.tmp"
  mv "$DATA/$f.tmp" "$DATA/$f"
done
cargo build --release --locked --manifest-path "$HERE/Cargo.toml"
install -m 755 "$HERE/target/release/dictate-stream" "$DEST/"
