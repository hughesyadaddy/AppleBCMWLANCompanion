#!/bin/bash
# Post-boot validation for BCMC or OCLP Wi-Fi setup.
# Run on hackintosh: sudo bash validate-setup.sh

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

pass() { echo -e "${GREEN}PASS${NC} $1"; }
fail() { echo -e "${RED}FAIL${NC} $1"; }
warn() { echo -e "${YELLOW}WARN${NC} $1"; }

echo "=== BCMC-Lab Setup Validator ==="
echo "macOS: $(sw_vers -productVersion 2>/dev/null || echo unknown)"
echo

ERRORS=0

# --- Kexts ---
echo "--- Kexts ---"
if kextstat 2>/dev/null | grep -q bcmc; then
  pass "AppleBCMWLANCompanion loaded"
  BCMC=1
else
  warn "BCMC not loaded"
  BCMC=0
fi

if kextstat 2>/dev/null | grep -qi "AirPortBrcmNIC"; then
  pass "AirPortBrcmNIC loaded (legacy/OCLP)"
  LEGACY=1
else
  LEGACY=0
fi

if kextstat 2>/dev/null | grep -q "AppleBCMWLANCore"; then
  pass "AppleBCMWLANCore loaded"
else
  fail "AppleBCMWLANCore not loaded — no Wi-Fi driver"
  ((ERRORS++)) || true
fi

if [[ "$BCMC" -eq 1 && "$LEGACY" -eq 1 ]]; then
  fail "BCMC + AirPortBrcmNIC both loaded — config conflict"
  ((ERRORS++)) || true
fi

# --- Wi-Fi interface ---
echo
echo "--- Wi-Fi ---"
if networksetup -listallhardwareports 2>/dev/null | grep -q "Wi-Fi"; then
  pass "Wi-Fi hardware port present"
else
  fail "No Wi-Fi hardware port"
  ((ERRORS++)) || true
fi

WIFI_IF=$(networksetup -listallhardwareports 2>/dev/null | awk '/Wi-Fi/{getline; print $2}' || true)
if [[ -n "$WIFI_IF" ]] && ifconfig "$WIFI_IF" 2>/dev/null | grep -q "status: active"; then
  pass "Wi-Fi interface ${WIFI_IF} active"
elif [[ -n "$WIFI_IF" ]] && ifconfig "$WIFI_IF" &>/dev/null; then
  warn "Wi-Fi interface ${WIFI_IF} exists but not associated"
else
  warn "Wi-Fi interface not up"
fi

# --- AWDL ---
echo
echo "--- AWDL / AirDrop ---"
if ifconfig awdl0 &>/dev/null; then
  pass "awdl0 interface exists"
  AWDL_STATE=$(ifconfig awdl0 2>/dev/null | grep "status:" || echo "unknown")
  echo "       ${AWDL_STATE}"
else
  if [[ "$LEGACY" -eq 1 ]]; then
    fail "awdl0 missing — OCLP path should create it"
    ((ERRORS++)) || true
  else
    warn "awdl0 missing (expected on BCMC path)"
  fi
fi

# AWDL capability in logs
if log show --last 10m 2>/dev/null | grep -q "awdl:1"; then
  pass "Kernel published WiFiCapability awdl:1"
else
  warn "No awdl:1 in recent logs"
fi

# --- Firmware (BCMC) ---
echo
echo "--- Firmware ---"
FW_PATH="/usr/local/share/firmware/wifi"
if [[ -d "$FW_PATH" ]]; then
  ls -la "$FW_PATH"/*.bin 2>/dev/null || warn "No .bin files in ${FW_PATH}"
else
  warn "Firmware directory ${FW_PATH} missing"
fi

# --- BCMC dmesg ---
echo
echo "--- BCMC kernel log ---"
if [[ "$BCMC" -eq 1 ]]; then
  sudo dmesg 2>/dev/null | grep bcmc | tail -5 || warn "No bcmc dmesg lines"
fi

# --- Continuity daemons ---
echo
echo "--- Continuity daemons ---"
for daemon in rapportd bluetoothd sharingd wifip2pd; do
  if pgrep -x "$daemon" &>/dev/null; then
    pass "${daemon} running"
  else
    warn "${daemon} not running"
  fi
done

# --- Summary ---
echo
echo "=== Summary ==="
if [[ "$ERRORS" -eq 0 ]]; then
  echo -e "${GREEN}No critical errors.${NC}"
else
  echo -e "${RED}${ERRORS} critical issue(s). See docs/DECISION-GUIDE.md${NC}"
fi

exit "$ERRORS"

# --- Plan gates (optional) ---
echo
echo "--- Plan gate receipts ---"
GATES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/artifacts/gates"
for g in P0-FINAL G-T1-FINAL G-T2-FINAL; do
  if [[ -f "${GATES_DIR}/${g}.pass" ]]; then
    pass "Gate ${g} recorded"
  fi
done

if [[ -f /usr/local/share/firmware/wifi/apple-43602-awdl.bin ]]; then
  pass "Track A Apple firmware installed"
elif [[ -f "${FW_PATH}/brcmfmac43602-pcie_7.35.177.61.bin" ]]; then
  warn "brcmfmac firmware (no AWDL) — run extract-apple-firmware-43602.sh for Track A"
fi

if ioreg -c AppleBCMWLANCore -l 2>/dev/null | grep -qi 'FirmwareLoaded.*Yes'; then
  pass "FirmwareLoaded=Yes"
fi
