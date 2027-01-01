#!/usr/bin/env bash
# Provision the pinned Bloody package tree and wgpu-native SDK into the ignored
# vendor directory for the Nix dev shell. Invoked by the `bloody` shell hook in
# flake.nix (nix develop .#bloody), which exports BLOODY_SRC and BLOODY_WGPU.
set -euo pipefail

if [[ -z "${BLOODY_SRC:-}" || -z "${BLOODY_WGPU:-}" ]]; then
    echo "setup-bloody.sh must run inside the Bloody Nix dev shell (nix develop .#bloody)" >&2
    exit 1
fi

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VENDOR="$ROOT/vendor/bloody"
MARKER="$VENDOR/.provisioned"
WANT="${BLOODY_SRC}|${BLOODY_WGPU}|vendor-v1"

if [[ -f "$MARKER" && "$(cat "$MARKER")" == "$WANT" ]]; then
    exit 0
fi

if [[ -d "$VENDOR" ]]; then
    chmod -R u+w "$VENDOR" 2>/dev/null || true
fi
rm -rf "$VENDOR"
mkdir -p "$VENDOR"
cp -R "$BLOODY_SRC/pkg" "$VENDOR/pkg"
chmod -R u+w "$VENDOR/pkg"

WGPU_DIR="$VENDOR/pkg/gpu_native/.wgpu"
mkdir -p "$WGPU_DIR/include" "$WGPU_DIR/static"
cp -R "$BLOODY_WGPU/include/." "$WGPU_DIR/include/"
cp "$BLOODY_WGPU/lib/libwgpu_native.a" "$WGPU_DIR/static/libwgpu_native.a"

# The pinned Bloody package hardcodes Homebrew's /opt/homebrew include/lib paths
# for libpng. This shell provides libpng through Nix (headers via BLOOD_CC,
# libraries via the Nix cc-wrapper), so drop the Homebrew flags instead of
# letting the linker resolve an unmanaged Homebrew dylib first.
python3 - "$VENDOR/pkg/platform_native/package.blood" <<'PY'
import sys
from pathlib import Path

path = Path(sys.argv[1])
text = path.read_text()
text = text.replace('"-I/opt/homebrew/include", ', '')
text = text.replace('ld_flags: ["-L/opt/homebrew/lib"]', 'ld_flags: []')
path.write_text(text)
PY

printf '%s' "$WANT" > "$MARKER"
