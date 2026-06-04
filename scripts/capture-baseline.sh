#!/bin/bash
# P0-2: Snapshot EFI config and pre-change IOReg/dmesg.
# Run on hackintosh from repo root: sudo bash scripts/capture-baseline.sh [EFI_OC_PATH]

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${REPO_ROOT}/artifacts/baseline"
EFI_OC="${1:-/Volumes/EFI/EFI/OC}"

mkdir -p "$OUT"

echo "=== P0-2 Baseline Capture ==="
echo "Output: ${OUT}"
echo

if [[ -f "${EFI_OC}/config.plist" ]]; then
  cp "${EFI_OC}/config.plist" "${OUT}/config.plist.pre-change"
  echo "Saved config.plist.pre-change"
else
  echo "WARN: ${EFI_OC}/config.plist not found — copy manually before changes"
fi

if [[ -d "${EFI_OC}/Kexts" ]]; then
  ls -la "${EFI_OC}/Kexts" > "${OUT}/kexts.txt"
  echo "Saved kexts.txt"
else
  echo "WARN: ${EFI_OC}/Kexts not found"
fi

ioreg -c AppleBCMWLANCore -l > "${OUT}/ioreg-bcm-pre.txt" 2>/dev/null || true
if [[ -s "${OUT}/ioreg-bcm-pre.txt" ]]; then
  echo "Saved ioreg-bcm-pre.txt"
else
  echo "(no AppleBCMWLANCore — empty ioreg capture expected on pre-boot lab Mac)"
fi

if command -v dmesg &>/dev/null; then
  dmesg 2>/dev/null | grep -i bcmc > "${OUT}/dmesg-bcmc-pre.txt" || true
  echo "Saved dmesg-bcmc-pre.txt"
fi

echo
echo "Done. Restore with: cp ${OUT}/config.plist.pre-change ${EFI_OC}/config.plist"
