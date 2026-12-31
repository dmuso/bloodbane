#!/usr/bin/env python3
"""Validate `orc see --film --json` output for the OrcBlood Bloodbane demo."""
import json
import sys
from pathlib import Path

EXPECTED = {
    "state": "playing",
    "save": 1,
    "cancel": 1,
    "disabled": 0,
    "sound": "on",
    "name": "Bloodbane",
    "filter": "panel",
    "selection": "seen",
    "blur": "seen",
    "checks": "passed",
}


def main() -> int:
    if len(sys.argv) != 2:
        print("usage: check-orcblood.py SEE_JSON", file=sys.stderr)
        return 2
    report = json.loads(Path(sys.argv[1]).read_text())
    if report.get("verdict") != "pass" or report.get("problems"):
        print(f"orcblood e2e: verdict={report.get('verdict')} problems={report.get('problems')}", file=sys.stderr)
        return 1
    numbers = report.get("numbers", {})
    for key, want in EXPECTED.items():
        got = numbers.get(key)
        if got != want:
            print(f"orcblood e2e: numbers.{key}={got!r}, expected {want!r}", file=sys.stderr)
            return 1
    if report.get("width") != 640 or report.get("height") != 360:
        print(f"orcblood e2e: size {report.get('width')}x{report.get('height')}, expected 640x360", file=sys.stderr)
        return 1
    print(f"orcblood e2e: verdict=pass checks=passed pictures={report.get('pictures')} step={report.get('step')}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
