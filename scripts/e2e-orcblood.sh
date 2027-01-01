#!/usr/bin/env bash
# Stage, build and capture the OrcBlood Bloodbane demo; validate state and frames; encode the README GIF.
# Retained Blood 0.0.26 consumer: non-gating and expected to fail until the engine moves to Blood 0.0.29.
# Runs inside `nix develop .#orc`.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

FRAMES="${DEMO_FRAMES:-72}"
FPS="${DEMO_FPS:-12}"
WIDTH="${DEMO_WIDTH:-1280}"
HEIGHT="${DEMO_HEIGHT:-720}"
GATE_TIMEOUT="${GATE_TIMEOUT:-240}"
OUT="$ROOT/target/e2e/orcblood"

scripts/setup-orcblood.sh

rm -rf "$OUT"
mkdir -p "$OUT/frames"
(
    cd "$ROOT/vendor/orcblood"
    timeout --kill-after=10s "${GATE_TIMEOUT}s" node "$ORC_BLOOD_SRC/cli/orc.mjs" check --quick \
        | tee "$OUT/check.log"
    timeout --kill-after=10s "${GATE_TIMEOUT}s" node "$ORC_BLOOD_SRC/cli/orc.mjs" see \
        --film --for 6s --size "${WIDTH}x${HEIGHT}" --level low \
        --out "$OUT/orcblood-demo.webm" --json > "$OUT/see.json"
)

python3 - "$OUT/see.json" "$WIDTH" "$HEIGHT" <<'PY'
import json
import sys
from pathlib import Path

EXPECTED = {
    "state": "playing", "save": 1, "cancel": 1, "disabled": 0, "sound": "on",
    "name": "Bloodbane", "filter": "panel", "selection": "seen", "blur": "seen",
    "checks": "passed",
}
report = json.loads(Path(sys.argv[1]).read_text())
want_width = int(sys.argv[2])
want_height = int(sys.argv[3])
if report.get("verdict") != "pass" or report.get("problems"):
    raise SystemExit(f"orcblood e2e: verdict={report.get('verdict')} problems={report.get('problems')}")
numbers = report.get("numbers", {})
for key, want in EXPECTED.items():
    got = numbers.get(key)
    if got != want:
        raise SystemExit(f"orcblood e2e: numbers.{key}={got!r}, expected {want!r}")
if report.get("width") != want_width or report.get("height") != want_height:
    raise SystemExit(f"orcblood e2e: size {report.get('width')}x{report.get('height')}, expected {want_width}x{want_height}")
print(f"orcblood e2e: verdict=pass checks=passed pictures={report.get('pictures')} step={report.get('step')}")
PY

ffmpeg -hide_banner -loglevel error -y -i "$OUT/orcblood-demo.webm" \
    -vf "fps=$FPS" "$OUT/frames/frame_%04d.png"
python3 scripts/lib/check-frames.py "$OUT/frames" "$FRAMES" "$WIDTH" "$HEIGHT"
scripts/lib/encode-gif.sh "$OUT/frames" "$FPS" docs/media/orcblood-demo.gif
