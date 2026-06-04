#!/usr/bin/env python3
"""
Attempt to unwrap Apple's ZSIB Wi-Fi firmware container (kext-embedded blobs).
Output is written to artifacts/firmware/carve/ for inspection — may NOT be BCMC-loadable.

Usage:
  python3 scripts/unwrap-zsib-firmware.py /path/to/blob.bin
  python3 scripts/unwrap-zsib-firmware.py /path/to/AirPortBrcmNIC.kext
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
CARVE = REPO / "artifacts" / "firmware" / "carve"


def find_zsib_blobs(root: Path) -> list[Path]:
    if root.is_file():
        return [root]
    blobs = []
    for p in root.rglob("*"):
        if not p.is_file() or p.stat().st_size < 4096:
            continue
        with p.open("rb") as f:
            if f.read(4) == b"ZSIB":
                blobs.append(p)
    return blobs


def try_unwrap(data: bytes) -> tuple[bytes | None, str]:
    if len(data) < 16 or data[:4] != b"ZSIB":
        return None, "not ZSIB"

    # Heuristic: scan for brcmfmac rambin magic after header (80 f1 40 b8) or TRX (HDR0)
    for magic, label in ((b"\x80\xf1\x40\xb8", "rambin"), (b"HDR0", "trx")):
        idx = data.find(magic, 4)
        if idx != -1:
            return data[idx:], f"slice@{idx} ({label})"

    # Some Apple containers use length-prefixed chunks; try skipping fixed header sizes
    for skip in (0x40, 0x80, 0x100, 0x200, 0x400):
        if skip < len(data) and data[skip:skip + 4] in (b"\x80\xf1\x40\xb8", b"HDR0"):
            return data[skip:], f"header_skip=0x{skip:x}"

    return None, "no known inner magic"


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("source", type=Path)
    args = ap.parse_args()
    CARVE.mkdir(parents=True, exist_ok=True)

    blobs = find_zsib_blobs(args.source)
    if not blobs:
        print("No ZSIB blobs found", file=sys.stderr)
        return 1

    ok = 0
    for src in blobs:
        data = src.read_bytes()
        inner, note = try_unwrap(data)
        out = CARVE / f"{src.stem}-unwrapped.bin"
        meta = CARVE / f"{src.stem}-unwrap.txt"
        meta.write_text(f"source={src}\nsize={len(data)}\nresult={note}\n")
        if inner:
            out.write_bytes(inner)
            print(f"OK {src.name} -> {out.name} ({note}, {len(inner)} bytes)")
            ok += 1
        else:
            print(f"FAIL {src.name}: {note} (raw saved for RE)")
            (CARVE / f"{src.stem}-raw.zsib").write_bytes(data)

    return 0 if ok else 2


if __name__ == "__main__":
    sys.exit(main())
