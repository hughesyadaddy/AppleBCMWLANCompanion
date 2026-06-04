#!/bin/bash
# T1-A-1: Extract Apple AWDL-capable firmware for BCM43602 from AirPortBrcmNIC.kext.
# Usage: sudo bash scripts/extract-apple-firmware-43602.sh /path/to/AirPortBrcmNIC.kext|.ipsw

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="${1:-}"
FW_DIR="/usr/local/share/firmware/wifi"
OUT_BIN="${FW_DIR}/apple-43602-awdl.bin"
ART_DIR="${REPO_ROOT}/artifacts/firmware"
MANIFEST="${ART_DIR}/apple-43602-awdl.manifest.json"
SHA_FILE="${ART_DIR}/apple-43602-awdl.sha256"
B64_FILE="${ART_DIR}/apple-43602-awdl.hash.b64"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

die() { echo "ERROR: $*" >&2; exit 1; }
[[ -n "$SRC" ]] || die "Usage: sudo bash $0 /path/to/AirPortBrcmNIC.kext|.ipsw"

find_firmware_in_kext() {
  local kext="$1"
  local res="${kext}/Contents/Resources"
  [[ -d "$res" ]] || return 1
  local candidate=""
  for pattern in '*43602*' '*43ba*' '*4360*'; do
    candidate=$(find "$res" -maxdepth 1 -type f \( -iname "${pattern}.bin" -o -iname "${pattern}.trx" \) 2>/dev/null | head -1)
    [[ -n "$candidate" ]] && { echo "$candidate"; return 0; }
  done
  candidate=$(find "$res" -maxdepth 1 -type f \( -iname '*.bin' -o -iname '*.trx' \) -size +100k 2>/dev/null | xargs ls -S 2>/dev/null | head -1)
  [[ -n "$candidate" ]] && { echo "$candidate"; return 0; }
  return 1
}

resolve_source() {
  if [[ -d "$SRC" && -f "${SRC}/Contents/Info.plist" ]]; then
    echo "$SRC"; return
  fi
  if [[ -f "$SRC" && "$SRC" == *.ipsw ]]; then
    unzip -q -o "$SRC" "*/AirPortBrcmNIC.kext/*" -d "$WORK" 2>/dev/null || true
    local found
    found=$(find "$WORK" -name 'AirPortBrcmNIC.kext' -type d 2>/dev/null | head -1)
    [[ -n "$found" ]] || die "AirPortBrcmNIC.kext not found in IPSW"
    echo "$found"; return
  fi
  die "Source must be AirPortBrcmNIC.kext directory or .ipsw file"
}

KEXT="$(resolve_source)"
FW_SRC="$(find_firmware_in_kext "$KEXT")" || die "No firmware blob in ${KEXT}/Contents/Resources"

echo "=== T1-A-1 Apple Firmware Extract ==="
echo "Source: ${FW_SRC}"
echo "Target: ${OUT_BIN}"

mkdir -p "$FW_DIR" "$ART_DIR"
cp "$FW_SRC" "$OUT_BIN"
chmod 644 "$OUT_BIN"
chown root:wheel "$OUT_BIN" 2>/dev/null || true

SHA256=$(shasum -a 256 "$OUT_BIN" | awk '{print $1}')
echo "$SHA256" > "$SHA_FILE"
echo -n "$SHA256" | xxd -r -p | base64 > "$B64_FILE"

if [[ -f "$MANIFEST" ]]; then
  OLD=$(python3 -c "import json; print(json.load(open('$MANIFEST')).get('sha256',''))" 2>/dev/null || echo "")
  [[ "$OLD" == "$SHA256" ]] && echo "Already current. Hash: $(cat "$B64_FILE")" && exit 0
fi

TS="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
SIZE=$(stat -f%z "$OUT_BIN" 2>/dev/null || stat -c%s "$OUT_BIN")
MAGIC=$(xxd -l 4 -p "$OUT_BIN")

python3 - <<PY
import json
print(json.dumps({
  "file": "${OUT_BIN}",
  "source_blob": "${FW_SRC}",
  "sha256": "${SHA256}",
  "size_bytes": ${SIZE},
  "magic_hex": "${MAGIC}",
  "extracted_at": "${TS}"
}, indent=2))
PY > "$MANIFEST"

echo "SHA-256: ${SHA256}"
echo "bcmc-firmware-hash:"
cat "$B64_FILE"
