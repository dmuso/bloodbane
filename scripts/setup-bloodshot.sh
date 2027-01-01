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
mkdir -p \
    "$STAGE/libs/bloodbane/src" \
    "$STAGE/libs/bloodbane_demo" \
    "$STAGE/src/examples/studies"

cp "$ROOT/package.blood" "$STAGE/libs/bloodbane/package.blood"
cp "$ROOT/src/"*.blood "$STAGE/libs/bloodbane/src/"
cp "$ROOT/demos/shared/package.blood" "$STAGE/libs/bloodbane_demo/package.blood"
cp "$ROOT/demos/shared/demo.blood" "$STAGE/libs/bloodbane_demo/demo.blood"
cp "$ROOT/demos/bloodshot/adapter.blood" "$STAGE/src/examples/studies/bloodbane_adapter.blood"
cp "$ROOT/demos/bloodshot/bloodbane_demo.blood" "$STAGE/src/examples/studies/bloodbane_demo.blood"

python3 - "$STAGE" <<'PY'
import re
import sys
from pathlib import Path

stage = Path(sys.argv[1])

workspace = stage / "workspace.blood"
text = workspace.read_text()
needed = ["libs/bloodbane", "libs/bloodbane_demo"]
text = re.sub(r',?\s*"libs/bloodbane_bloodshot"', '', text)
if "libs/bloodbane" not in text:
    m = re.search(r"members:\s*\[(.*?)\]", text, re.S)
    if not m:
        raise SystemExit("setup-bloodshot: workspace.blood has no members list")
    body = m.group(1).rstrip()
    additions = "".join(f'\n        "{m}",' for m in needed)
    new_body = (body + additions).rstrip(",") + "\n    "
    text = text[:m.start(1)] + new_body + text[m.end(1):]
workspace.write_text(text)

package = stage / "src" / "package.blood"
text = package.read_text()
text = re.sub(r'\n\s*Dep \{ name: "bloodbane_bloodshot" \}', '', text)
package.write_text(text)
if 'name: "bloodbane"' not in text.split("deps:", 1)[-1].split("]", 1)[0]:
    m = re.search(r"deps:\s*\[", text)
    if not m:
        raise SystemExit("setup-bloodshot: src/package.blood has no deps list")
    inserted = (
        '\n        Dep { name: "bloodbane" }'
        '\n        Dep { name: "bloodbane_demo" }'
    )
    text = text[:m.end()] + inserted + text[m.end():]
    package.write_text(text)
PY
