#!/usr/bin/env bash
# Stage the OrcBlood demo game into vendor/orcblood from the pinned orc-blood input.
# Runs inside `nix develop .#orc` (needs node); the stage is gitignored.
set -euo pipefail

if [[ -z "${ORC_BLOOD_SRC:-}" ]]; then
    echo "setup-orcblood.sh must run inside the OrcBlood Nix dev shell (nix develop .#orc)" >&2
    exit 1
fi

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
STAGE="$ROOT/vendor/orcblood"

# Ensure OrcBlood's pinned compiler/browser toolchain is present (no-op when installed).
node "$ORC_BLOOD_SRC/cli/orc.mjs" doctor --install >/dev/null

rm -rf "$STAGE"
node "$ORC_BLOOD_SRC/cli/orc.mjs" new "$STAGE" --from arena >/dev/null

rm -rf "$STAGE/game" "$STAGE/plays" "$STAGE/assets"
mkdir -p \
    "$STAGE/game" \
    "$STAGE/assets" \
    "$STAGE/libs/bloodbane/src" \
    "$STAGE/libs/bloodbane_demo" \
    "$STAGE/libs/bloodbane_orcblood"

cp "$ROOT/demos/orcblood/game/"*.blood "$STAGE/game/"
cp "$ROOT/demos/orcblood/game/package.blood" "$STAGE/game/package.blood"
cp "$ROOT/package.blood" "$STAGE/libs/bloodbane/package.blood"
cp "$ROOT/src/"*.blood "$STAGE/libs/bloodbane/src/"
cp "$ROOT/pkg/bloodbane_demo/package.blood" "$STAGE/libs/bloodbane_demo/package.blood"
cp "$ROOT/pkg/bloodbane_demo/demo.blood" "$STAGE/libs/bloodbane_demo/demo.blood"
cp "$ROOT/demos/orcblood/adapter/package.blood" "$STAGE/libs/bloodbane_orcblood/package.blood"
cp "$ROOT/demos/orcblood/adapter/painter.blood" "$STAGE/libs/bloodbane_orcblood/painter.blood"

cat > "$STAGE/workspace.blood" <<'WS'
Workspace {
    toolchain: "0.0.26"
    members: ["game", "engine/figure", "engine/kit", "engine/lens", "engine/model", "engine/plain", "engine/render", "engine/sun", "engine/texture", "libs/bloodbane", "libs/bloodbane_demo", "libs/bloodbane_orcblood"]
}
WS

printf '%s' "${ORC_BLOOD_SRC}" > "$STAGE/.bloodbane-stage"
