#!/usr/bin/env bash
# Encode captured PNG frames into a small, palette-optimised looping GIF.
# usage: scripts/encode-gif.sh FRAMES_DIR FPS OUT.gif
set -euo pipefail

if [[ $# -ne 3 ]]; then
    echo "usage: $0 FRAMES_DIR FPS OUT.gif" >&2
    exit 2
fi

FRAMES_DIR="$1"
FPS="$2"
OUT="$3"

shopt -s nullglob
frames=("$FRAMES_DIR"/frame_*.png)
shopt -u nullglob
if [[ ${#frames[@]} -lt 2 ]]; then
    echo "encode-gif.sh: need at least 2 frame_*.png files in $FRAMES_DIR (found ${#frames[@]})" >&2
    exit 1
fi

mkdir -p "$(dirname "$OUT")"
tmp_out="${OUT}.tmp.gif"
ffmpeg -hide_banner -loglevel error -y \
    -framerate "$FPS" -i "$FRAMES_DIR/frame_%04d.png" \
    -vf "split[s0][s1];[s0]palettegen=max_colors=96:stats_mode=diff[p];[s1][p]paletteuse=dither=bayer:bayer_scale=4" \
    -loop 0 "$tmp_out"
mv "$tmp_out" "$OUT"
echo "encoded ${#frames[@]} frames -> $OUT ($(wc -c < "$OUT") bytes)"
