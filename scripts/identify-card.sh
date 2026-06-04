#!/bin/bash
# Detect Broadcom Wi-Fi chip and recommend OpenCore path.
# Run on the hackintosh: sudo bash identify-card.sh

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

echo "=== BCMC-Lab Wi-Fi Card Detector ==="
echo

# --- PCI device (Broadcom Wi-Fi: vendor 0x14e4) ---
VENDOR=""
DEVICE=""
VENDOR_HEX=""
DEVICE_HEX=""

if command -v ioreg &>/dev/null; then
  BCM_REG=$(ioreg -l -p IOService -w0 -r -c IOPCIDevice 2>/dev/null \
    | awk '/"vendor-id" = 0x14e4/{found=1} found && /"device-id"/{print; exit}' || true)
  if [[ -n "$BCM_REG" ]]; then
    DEVICE_HEX=$(echo "$BCM_REG" | sed -n 's/.*"device-id" = \(0x[0-9a-fA-F]*\).*/\1/p')
    VENDOR_HEX="0x14e4"
    DEVICE=$((DEVICE_HEX))
  fi
fi

if [[ -z "$DEVICE_HEX" ]] && command -v system_profiler &>/dev/null; then
  PCI_LINE=$(system_profiler SPPCIDataType 2>/dev/null \
    | grep -E "802\.11|AirPort|Wi-Fi|14e4" -A8 | head -25 || true)
  [[ -n "$PCI_LINE" ]] && echo "$PCI_LINE"
  # system_profiler sometimes shows "Device ID: 0x43ba"
  DEVICE_HEX=$(system_profiler SPPCIDataType 2>/dev/null \
    | grep -i "device id" | grep -i "14e4\|43ba\|43a3\|4464" | head -1 \
    | sed -n 's/.*0x\([0-9a-fA-F]*\).*/0x\1/p' || true)
  [[ -n "$DEVICE_HEX" ]] && VENDOR_HEX="0x14e4" && DEVICE=$((DEVICE_HEX))
fi

if [[ -n "$DEVICE_HEX" ]]; then
  echo
  echo -e "${CYAN}Broadcom Wi-Fi PCI IDs:${NC} vendor=${VENDOR_HEX} device=${DEVICE_HEX}"
else
  echo
  echo -e "${YELLOW}No Broadcom (14e4) Wi-Fi PCI device found.${NC}"
  echo "This Mac may use Apple Silicon integrated Wi-Fi or Intel."
fi

# --- Loaded kexts ---
echo
echo "=== Loaded Wi-Fi kexts ==="
kextstat 2>/dev/null | grep -iE 'bcmc|BCMWLAN|80211|Skywalk|AirPort|Lilu' || echo "(none matched)"

# --- SIP ---
echo
echo "=== System integrity ==="
if command -v csrutil &>/dev/null; then
  csrutil status 2>/dev/null || true
fi

# --- AWDL interface ---
echo
echo "=== AWDL interface ==="
if ifconfig awdl0 &>/dev/null; then
  echo -e "${GREEN}awdl0 EXISTS${NC}"
  ifconfig awdl0 | head -5
else
  echo -e "${RED}awdl0 NOT FOUND${NC}"
fi

# --- BCMC loaded? ---
echo
echo "=== BCMC status ==="
if kextstat 2>/dev/null | grep -q bcmc; then
  echo -e "${YELLOW}BCMC is loaded (rootless path active)${NC}"
  BCMC_LOADED=1
else
  echo "BCMC not loaded"
  BCMC_LOADED=0
fi

# --- Legacy driver? ---
if kextstat 2>/dev/null | grep -qi "AirPortBrcmNIC"; then
  echo -e "${GREEN}AirPortBrcmNIC loaded (legacy/OCLP path active)${NC}"
  LEGACY_LOADED=1
else
  echo "AirPortBrcmNIC not loaded"
  LEGACY_LOADED=0
fi

# --- Recommendation ---
echo
echo "=== Recommendation ==="

case "${DEVICE:-}" in
  17338) CHIP="BCM43602"; AIRDROP_HW=1 ;;
  0x43ba|43ba) CHIP="BCM43602"; AIRDROP_HW=1 ;;
  17315) CHIP="BCM4350 (DW1820A)"; AIRDROP_HW=0 ;;
  0x43a3|43a3) CHIP="BCM4350 (DW1820A)"; AIRDROP_HW=0 ;;
  17556) CHIP="BCM4388"; AIRDROP_HW=1 ;;
  0x4434|4434) CHIP="BCM4388"; AIRDROP_HW=1 ;;
  17508) CHIP="BCM4364"; AIRDROP_HW=1 ;;
  0x4464|4464) CHIP="BCM4364"; AIRDROP_HW=1 ;;
  17544) CHIP="BCM4377"; AIRDROP_HW=0 ;;
  0x4488|4488) CHIP="BCM4377"; AIRDROP_HW=0 ;;
  "")
    CHIP="Not detected (native Apple Wi-Fi or no Broadcom PCIe card)"
    AIRDROP_HW=0
    ;;
  *)
    CHIP="Unknown (device-id=${DEVICE_HEX:-?})"
    AIRDROP_HW=0
    ;;
esac

echo "Detected chip: ${CHIP}"

if [[ "$BCMC_LOADED" -eq 1 && "$LEGACY_LOADED" -eq 1 ]]; then
  echo -e "${RED}CONFLICT: Both BCMC and AirPortBrcmNIC loaded. Pick one path.${NC}"
elif [[ "$BCMC_LOADED" -eq 1 ]]; then
  echo -e "${YELLOW}Active: BCMC (rootless).${NC}"
  echo "  Track A AWDL: opencore/bcmc/tier1-apple-firmware.plist.snippet"
  echo "  Track B 4388: opencore/bcm4388/ (after G-T1-FINAL)"
elif [[ "$LEGACY_LOADED" -eq 1 ]]; then
  echo -e "${GREEN}Active: OCLP legacy. AirDrop should work on 43602/4360.${NC}"
  echo "  Config: opencore/oclp-airdrop/"
elif [[ "$AIRDROP_HW" -eq 1 ]]; then
  echo -e "${GREEN}Hardware supports AirDrop.${NC}"
  echo "  SIP-on AWDL (43602): docs/PHASE-GATES.md Track A"
  echo "  SIP-off legacy: opencore/oclp-airdrop/"
else
  echo -e "${YELLOW}This chip has no working AirDrop path on hackintosh.${NC}"
  echo "  Best option: opencore/bcmc/ (or Intel Wi-Fi / Ethernet)"
fi

echo
echo "=== Bluetooth / Handoff ==="
if pgrep -x bluetoothd &>/dev/null; then
  STATE=$(system_profiler SPBluetoothDataType 2>/dev/null | grep -i 'State:' | head -1 | xargs || true)
  echo "bluetoothd running. ${STATE}"
else
  echo "bluetoothd not running."
fi
echo "BT gate analysis: bash scripts/analyze-bt-stack.sh"
echo "Rootless BT stack: opencore/bluetooth/  (kext -bccontbt forces USB transport)"
echo "Handoff (BLE): opencore/continuity/ (independent of Wi-Fi path)"
echo "Full guide: docs/DECISION-GUIDE.md"
