#!/usr/bin/env bash
# Build and run the Bloody Bloodbane demo runner; validate state and frames; encode the README GIF.
# Runs inside `nix develop .#bloody`.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

FRAMES="${DEMO_FRAMES:-72}"
FPS="${DEMO_FPS:-12}"
WIDTH="${DEMO_WIDTH:-1280}"
HEIGHT="${DEMO_HEIGHT:-720}"
GATE_TIMEOUT="${GATE_TIMEOUT:-240}"
BIN="target/bloody/bloodbane_bloody_demo"
OUT="target/e2e/bloody"

mkdir -p target/bloody
blood build bloodbane_bloody_demo.main -o "$BIN"

rm -rf "$OUT"
mkdir -p "$OUT/frames"
timeout --kill-after=10s "${GATE_TIMEOUT}s" "./$BIN" "$OUT/frames" \
    --frames "$FRAMES" --width "$WIDTH" --height "$HEIGHT" | tee "$OUT/run.log"
grep -q "checks=passed" "$OUT/run.log"
grep -Eq "wgpu_errors=0([^0-9]|$)" "$OUT/run.log"

python3 scripts/lib/check-frames.py "$OUT/frames" "$FRAMES" "$WIDTH" "$HEIGHT"
scripts/lib/encode-gif.sh "$OUT/frames" "$FPS" docs/media/bloody-demo.gif
