#!/usr/bin/env bash
# Stage, build and capture the Bloodshot Bloodbane film; validate frames; encode the README GIF.
# Runs inside `nix develop .#bloodshot`.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

FRAMES="${DEMO_FRAMES:-72}"
FPS="${DEMO_FPS:-12}"
WIDTH="${DEMO_WIDTH:-1280}"
HEIGHT="${DEMO_HEIGHT:-720}"
OUT="$ROOT/target/e2e/bloodshot"
TIMEOUT_BIN="$(command -v timeout || true)"

scripts/setup-bloodshot.sh

rm -rf "$OUT"
mkdir -p "$OUT/raw" "$OUT/frames"

# Build with the Nix shell's Blood 0.0.29 compiler (and system clang on macOS).
(
    if command -v blood >/dev/null 2>&1; then
        export BLOOD_BIN="$(command -v blood)"
        export BLOOD_STD_STORE="$(dirname "$BLOOD_BIN")/std-store"
    fi
    if [[ "$(uname -s)" == Darwin ]]; then
        unset NIX_CFLAGS_COMPILE SDKROOT MACOSX_DEPLOYMENT_TARGET NIX_CC DEVELOPER_DIR BLOOD_CC CC CXX LD
        unset NIX_ENFORCE_NO_NATIVE NIX_BINTOOLS NIX_BINTOOLS_WRAPPER_TARGET_HOST_arm64_apple_darwin NIX_CC_WRAPPER_TARGET_HOST_arm64_apple_darwin
        export PATH="/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:$PATH"
        export CC="/usr/bin/clang"
        export CXX="/usr/bin/clang++"
    fi
    cd "$ROOT/vendor/bloodshot"
    if [[ -n "$TIMEOUT_BIN" ]]; then
        "$TIMEOUT_BIN" --kill-after=10s 900s ./scripts/bloodshot build libs/bloodbane_bloodshot_demo/bloodbane_demo.blood
    else
        ./scripts/bloodshot build libs/bloodbane_bloodshot_demo/bloodbane_demo.blood
    fi
) | tee "$OUT/build.log"

AT="$(python3 -c "print(','.join(f'f{i}' for i in range($FRAMES)))")"
(
    cd "$ROOT/vendor/bloodshot"
    ./target/bloodbane_demo --stills "$OUT/raw" --at "$AT" --no-audio > "$OUT/stills.log"
)

python3 - "$OUT/raw" "$OUT/frames" "$FRAMES" <<'PY'
import sys
from pathlib import Path

raw, out, count = Path(sys.argv[1]), Path(sys.argv[2]), int(sys.argv[3])
out.mkdir(parents=True, exist_ok=True)
for old in out.glob("frame_*.png"):
    old.unlink()
for i in range(count):
    src = raw / f"f{i}.png"
    if not src.exists():
        raise SystemExit(f"bloodshot e2e: missing still {src}")
    (out / f"frame_{i:04d}.png").write_bytes(src.read_bytes())
print(f"bloodshot e2e: normalised {count} stills")
PY

python3 scripts/lib/check-frames.py "$OUT/frames" "$FRAMES" "$WIDTH" "$HEIGHT"
scripts/lib/encode-gif.sh "$OUT/frames" "$FPS" docs/media/bloodshot-demo.gif
