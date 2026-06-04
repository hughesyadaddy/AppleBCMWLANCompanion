#!/bin/bash
# Bundle the Wi-Fi firmware set this Mac's AppleBCMWLAN driver requested (runtime .trx form).
# Usage: bash scripts/bundle-firmware-from-system.sh [output-dir]
# Copies from /usr/share/firmware/wifi — BCMC/brcmfmac-ready, NOT kext ZSIB blobs.

set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:-${REPO}/artifacts/firmware/bundle-$(sw_vers -productVersion 2>/dev/null | tr '.' '-')}"
FW_ROOT="/usr/share/firmware/wifi"
ART="${REPO}/artifacts/firmware"
mkdir -p "$OUT" "$ART"

die() { echo "ERROR: $*" >&2; exit 1; }

REQ=$(ioreg -l 2>/dev/null | grep '"RequestedFiles"' | head -1) || die "No RequestedFiles in ioreg (Wi-Fi driver not loaded?)"
echo "RequestedFiles: $REQ"

python3 - <<'PY' "$REQ" "$FW_ROOT" "$OUT" "$ART"
import base64
import hashlib
import json
import re
import sys
from pathlib import Path

req_line, fw_root, out_dir, art = sys.argv[1:5]
out = Path(out_dir)
out.mkdir(parents=True, exist_ok=True)

# ioreg renders RequestedFiles as {"Key"="relative/path", ...}. Extract each
# "Key"="value" pair directly; do not attempt to coerce the line into JSON,
# because file paths and ioreg quoting break naive transforms.
KEYS = ("Firmware", "NVRAM", "Regulatory", "Platcfg", "TxCap", "Signature")
files = {}
for key in KEYS:
    pm = re.search(rf'"{re.escape(key)}"\s*=\s*"([^"]+)"', req_line)
    if pm:
        files[key] = pm.group(1)

if not files:
    sys.exit("Could not parse any RequestedFiles entries from ioreg output")

copied = {}
for key, rel in files.items():
    src = Path(fw_root) / rel
    if not src.is_file():
        print(f"WARN: missing {key}: {src}")
        continue
    dest = out / Path(rel).name
    dest.write_bytes(src.read_bytes())
    h = hashlib.sha256(dest.read_bytes()).hexdigest()
    copied[key] = {"source": str(src), "dest": str(dest), "sha256": h, "bytes": dest.stat().st_size}

manifest = out / "manifest.json"
manifest.write_text(json.dumps({"requested": files, "copied": copied}, indent=2))
print(json.dumps(copied, indent=2))

# If Firmware present, emit bcmc-firmware-hash for OpenCore
fw = copied.get("Firmware")
if fw:
    b64_path = Path(art) / "system-firmware.hash.b64"
    digest = bytes.fromhex(fw["sha256"])
    b64_path.write_bytes(base64.b64encode(digest))
    print(f"\nbcmc-firmware-path -> {fw['dest']}")
    print(f"bcmc-firmware-hash (base64) -> {b64_path}")
PY

echo "Bundle written to: $OUT"
