#!/usr/bin/env python3
"""Rename Bloodshot stills `fN.png` into the uniform `frame_NNNN.png` capture layout."""
import sys
from pathlib import Path


def main() -> int:
    if len(sys.argv) != 4:
        print("usage: frames-from-stills.py RAW_DIR OUT_DIR COUNT", file=sys.stderr)
        return 2
    raw = Path(sys.argv[1])
    out = Path(sys.argv[2])
    count = int(sys.argv[3])
    out.mkdir(parents=True, exist_ok=True)
    for old in out.glob("frame_*.png"):
        old.unlink()
    for i in range(count):
        src = raw / f"f{i}.png"
        if not src.exists():
            print(f"frames-from-stills: missing {src}", file=sys.stderr)
            return 1
        (out / f"frame_{i:04d}.png").write_bytes(src.read_bytes())
    print(f"frames-from-stills: wrote {count} frames to {out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
