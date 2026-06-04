#!/bin/bash
# Install brcmfmac firmware for BCMC path.
# Run on hackintosh: sudo bash install-firmware.sh [43602|4350]

set -euo pipefail

CHIP="${1:-43602}"
FW_DIR="/usr/local/share/firmware/wifi"

declare -A FW_FILE
declare -A FW_HASH

FW_FILE[43602]="brcmfmac43602-pcie_7.35.177.61.bin"
FW_HASH[43602]="bf4cfc23ee952a3d82ef33a0f5f87853201c98f1bed034876a910f354f37862d"

FW_FILE[4350]="brcmfmac4350-pcie_7.35.180.119.bin"
FW_HASH[4350]="5691d1e0ceb70baf18efb7a0ec6cb84feb9edd2d0700c525b42930c4e7e4b845"

if [[ -z "${FW_FILE[$CHIP]:-}" ]]; then
  echo "Usage: sudo bash install-firmware.sh [43602|4350]"
  exit 1
fi

FILE="${FW_FILE[$CHIP]}"
HASH="${FW_HASH[$CHIP]}"
DEST="${FW_DIR}/${FILE}"

echo "=== BCMC Firmware Installer ==="
echo "Chip: BCM${CHIP}"
echo "Target: ${DEST}"
echo

mkdir -p "$FW_DIR"

if [[ -f "$DEST" ]]; then
  EXISTING=$(shasum -a 256 "$DEST" | awk '{print $1}')
  if [[ "$EXISTING" == "$HASH" ]]; then
    echo "Firmware already installed with correct checksum."
    exit 0
  fi
  echo "Existing file checksum mismatch — will replace."
fi

# Find firmware: same dir as script, repo Firmwares/, or prompt
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_FW="${SCRIPT_DIR}/../AppleBCMWLANCompanion/Firmwares/BCM${CHIP}/${FILE}"
LOCAL_FW=""

for candidate in "$REPO_FW" "./${FILE}" "$HOME/Downloads/${FILE}"; do
  if [[ -f "$candidate" ]]; then
    LOCAL_FW="$candidate"
    break
  fi
done

if [[ -z "$LOCAL_FW" ]]; then
  echo "Firmware blob not found locally."
  echo
  echo "Download from:"
  echo "  https://github.com/0xFireWolf/AppleBCMWLANCompanion/tree/main/Firmwares/BCM${CHIP}"
  echo
  echo "Or from OpenWrt/firmware-brcm:"
  echo "  https://git.kernel.org/pub/scm/linux/kernel/git/firmware/linux-firmware.git"
  echo
  echo "Then re-run: sudo bash install-firmware.sh ${CHIP}"
  exit 1
fi

cp "$LOCAL_FW" "$DEST"
chmod 644 "$DEST"

ACTUAL=$(shasum -a 256 "$DEST" | awk '{print $1}')
if [[ "$ACTUAL" != "$HASH" ]]; then
  echo "ERROR: Checksum mismatch!"
  echo "  Expected: $HASH"
  echo "  Got:      $ACTUAL"
  exit 1
fi

echo "Installed: ${DEST}"
echo "SHA-256:   ${ACTUAL}"
echo
echo "Add to config.plist DeviceProperties (adjust PCI path):"
echo "  bcmc-firmware-path = ${DEST}"
echo
echo "Base64 hash for plist (bcmc-firmware-hash Data field):"
echo -n "$HASH" | xxd -r -p | base64
echo
echo "See opencore/bcmc/device-properties.plist.snippet"
