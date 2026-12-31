#!/usr/bin/env bash
# Run the staged Bloodshot launcher. On macOS use the system Xcode clang and strip
# Nix compiler wrapper overrides that conflict with Bloodshot's macOS SDK target.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# Prefer the Nix dev shell's Blood 0.0.29 compiler over Bloodshot's bundled download.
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
exec ./scripts/bloodshot "$@"
