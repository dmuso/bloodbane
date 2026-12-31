#!/usr/bin/env python3
"""Validate captured PNG demo frames: count, dimensions, non-trivial size and animation."""
import hashlib
import struct
import sys
from pathlib import Path


def main() -> int:
    if len(sys.argv) != 5:
        print("usage: check-frames.py FRAMES_DIR EXPECTED_COUNT WIDTH HEIGHT", file=sys.stderr)
        return 2
    frames_dir = Path(sys.argv[1])
    expected = int(sys.argv[2])
    width = int(sys.argv[3])
    height = int(sys.argv[4])
    frames = sorted(frames_dir.glob("frame_*.png"))
    if len(frames) != expected:
        print(f"frames-check: expected {expected} frame_*.png files, found {len(frames)} in {frames_dir}", file=sys.stderr)
        return 1
    hashes = set()
    for path in frames:
        data = path.read_bytes()
        if len(data) < 2048 or data[:8] != b"\x89PNG\r\n\x1a\n":
            print(f"frames-check: {path} is not a valid non-trivial PNG ({len(data)} bytes)", file=sys.stderr)
            return 1
        w, h = struct.unpack(">II", data[16:24])
        if (w, h) != (width, height):
            print(f"frames-check: {path} is {w}x{h}, expected {width}x{height}", file=sys.stderr)
            return 1
        hashes.add(hashlib.sha256(data).hexdigest())
    if len(hashes) < min(8, expected):
        print(f"frames-check: only {len(hashes)} distinct frames; the demo is not animating", file=sys.stderr)
        return 1
    if frames[0].read_bytes() == frames[-1].read_bytes():
        print("frames-check: first and last frames are identical", file=sys.stderr)
        return 1
    print(f"frames-check: count={len(frames)} unique={len(hashes)} size={width}x{height} status=passed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
