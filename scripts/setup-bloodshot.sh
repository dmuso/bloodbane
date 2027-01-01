#!/usr/bin/env bash
# Stage the pinned Bloodshot checkout into vendor/bloodshot and add the Bloodbane demo film.
# Runs inside `nix develop .#bloodshot`. The stage is gitignored.
set -euo pipefail

if [[ -z "${BLOODSHOT_SRC:-}" ]]; then
    echo "setup-bloodshot.sh must run inside the Bloodshot Nix dev shell (nix develop .#bloodshot)" >&2
    exit 1
fi

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
STAGE="$ROOT/vendor/bloodshot"
MARKER="$STAGE/.bloodshot-stage"

if [[ ! -f "$MARKER" || "$(cat "$MARKER")" != "$BLOODSHOT_SRC" ]]; then
    rm -rf "$STAGE"
    cp -R "$BLOODSHOT_SRC" "$STAGE"
    chmod -R u+w "$STAGE"
    (
        cd "$STAGE"
        BLOODSHOT_SKIP_OIDN=1 ./scripts/bloodshot setup --no-oidn >/dev/null
    )
    printf '%s' "$BLOODSHOT_SRC" > "$MARKER"
fi

rm -rf "$STAGE/libs"
rm -f "$STAGE/src/examples/studies/bloodbane_demo.blood" \
    "$STAGE/src/examples/studies/bloodbane_adapter.blood"
mkdir -p \
    "$STAGE/libs/bloodbane/pkg" \
    "$STAGE/libs/bloodbane_demo" \
    "$STAGE/libs/bloodbane_bloodshot" \
    "$STAGE/libs/bloodbane_bloodshot_demo"

cp "$ROOT/package.blood" "$STAGE/libs/bloodbane/package.blood"
cp "$ROOT/pkg/"*.blood "$STAGE/libs/bloodbane/pkg/"
cp -R "$ROOT/pkg/view" "$STAGE/libs/bloodbane/pkg/view"
cp "$ROOT/demos/shared/package.blood" "$STAGE/libs/bloodbane_demo/package.blood"
cp "$ROOT/demos/shared/demo.blood" "$STAGE/libs/bloodbane_demo/demo.blood"
cp -R "$ROOT/pkg/adapters/bloodshot/." "$STAGE/libs/bloodbane_bloodshot/"
cp "$ROOT/demos/bloodshot/package.blood" "$STAGE/libs/bloodbane_bloodshot_demo/package.blood"
cp "$ROOT/demos/bloodshot/bloodbane_demo.blood" "$STAGE/libs/bloodbane_bloodshot_demo/bloodbane_demo.blood"

python3 - "$STAGE" <<'PY'
import re
import sys
from pathlib import Path

stage = Path(sys.argv[1])

workspace = stage / "workspace.blood"
text = workspace.read_text()
needed = [
    "libs/bloodbane",
    "libs/bloodbane_demo",
    "libs/bloodbane_bloodshot",
    "libs/bloodbane_bloodshot_demo",
]
m = re.search(r"members:\s*\[(.*?)\]", text, re.S)
if not m:
    raise SystemExit("setup-bloodshot: workspace.blood has no members list")
entries = re.findall(r'"([^"]+)"', m.group(1))
entries = [e for e in entries if not e.startswith("libs/bloodbane")]
entries += needed
body = "\n" + ",\n".join(f'        "{e}"' for e in entries) + "\n    "
workspace.write_text(text[:m.start(1)] + body + text[m.end(1):])
PY
