#!/usr/bin/env bash
# Rewrite the README demo block from the animated GIFs present in docs/media.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
README="$ROOT/README.md"
MEDIA="$ROOT/docs/media"

python3 - "$README" "$MEDIA" <<'PY'
import sys
from pathlib import Path

readme_path = Path(sys.argv[1])
media_path = Path(sys.argv[2])
text = readme_path.read_text()

engines = [
    ("bloody", "Bloody", "Bloodbane controls rendered through Bloody's 2D `Draw2D` renderer."),
    ("orcblood", "OrcBlood", "Bloodbane controls rendered through OrcBlood's headless runner."),
    ("bloodshot", "Bloodshot", "Bloodbane controls rendered through Bloodshot's 2D stage."),
]

sections = []
for slug, label, note in engines:
    gif = media_path / f"{slug}-demo.gif"
    if not gif.exists():
        continue
    rel = gif.relative_to(readme_path.parent).as_posix()
    sections.append(
        f"### {label}\n\n"
        f"![{label} demo: Bloodbane controls in the {label} engine]({rel})\n\n"
        f"{note}\n"
    )

block = (
    "<!-- BEGIN:DEMOS -->\n"
    + ("\n".join(sections) if sections else "_No demo captures yet. Run `make test-e2e`._\n")
    + "<!-- END:DEMOS -->"
)

begin = "<!-- BEGIN:DEMOS -->"
end = "<!-- END:DEMOS -->"
if begin in text and end in text:
    start = text.index(begin)
    stop = text.index(end, start) + len(end)
    new_text = text[:start] + block + text[stop:]
else:
    new_text = text.rstrip() + "\n\n## Engine demos\n\n" + block + "\n"

if new_text != text:
    readme_path.write_text(new_text)
    print("updated README demo block")
else:
    print("README demo block already current")
PY
