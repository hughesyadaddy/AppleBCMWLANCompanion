#!/bin/bash
# T2-B-2: Install BCM4388 firmware bundle
# Usage: sudo bash scripts/install-firmware-4388.sh /path/to/bundle
#        sudo bash scripts/install-firmware-4388.sh --uninstall

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEST="/usr/local/share/Firmware/Wifi"
ART="${REPO_ROOT}/artifacts/firmware/4388-manifest.json"
TRX="${DEST}/BCM4388-firmware.trx"
NVRAM="${DEST}/BCM4388-nvram.txt"
CLMB="${DEST}/BCM4388-regulatory.clmb"
PLAT="${DEST}/PlatformConfig-4388.plist"

if [[ "${1:-}" == "--uninstall" ]]; then
  rm -f "$TRX" "$NVRAM" "$CLMB" "$PLAT" "$ART"
  echo "4388 bundle removed."; exit 0
fi

SRC="${1:-}"
[[ -n "$SRC" && -d "$SRC" ]] || { echo "Usage: sudo bash $0 /path/to/bundle"; exit 1; }

find_one() { find "$1" -maxdepth 2 -type f -iname "$2" 2>/dev/null | head -1; }

TRX_SRC=$(find_one "$SRC" '*.trx') || { echo "ERROR: .trx missing"; exit 1; }
NVRAM_SRC=$(find_one "$SRC" '*nvram*.txt') || { echo "ERROR: nvram missing"; exit 1; }
CLMB_SRC=$(find_one "$SRC" '*.clmb') || { echo "ERROR: clmb missing"; exit 1; }
PLAT_SRC=$(find_one "$SRC" 'PlatformConfig*.plist') || { echo "ERROR: PlatformConfig missing"; exit 1; }

mkdir -p "$DEST"
install -m 644 "$TRX_SRC" "$TRX"
install -m 644 "$NVRAM_SRC" "$NVRAM"
install -m 644 "$CLMB_SRC" "$CLMB"
install -m 644 "$PLAT_SRC" "$PLAT"

sha() { shasum -a 256 "$1" | awk '{print $1}'; }
python3 - <<PY
import json, datetime
print(json.dumps({
  "installed_at": datetime.datetime.utcnow().strftime("%Y-%m-%dT%H:%M:%SZ"),
  "files": {
    "trx": {"path": "${TRX}", "sha256": "$(sha "$TRX")"},
    "nvram": {"path": "${NVRAM}", "sha256": "$(sha "$NVRAM")"},
    "clmb": {"path": "${CLMB}", "sha256": "$(sha "$CLMB")"},
    "platform_config": {"path": "${PLAT}", "sha256": "$(sha "$PLAT")"}
  }
}, indent=2))
PY > "$ART"
echo "Installed 4388 bundle to ${DEST}"
