#!/bin/bash
# Run plan gates and write pass/fail receipts to artifacts/gates/
# Usage: sudo bash scripts/run-gate.sh GATE_ID

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GATES_DIR="${REPO_ROOT}/artifacts/gates"
BASELINE="${REPO_ROOT}/artifacts/baseline"
mkdir -p "$GATES_DIR"

GATE="${1:-}"
if [[ -z "$GATE" ]]; then
  echo "Usage: sudo bash scripts/run-gate.sh GATE_ID"
  echo "Gates: P0-FINAL G-T1-1 G-T1-2 G-T1-3 G-T1-4 G-T1-FINAL G-T2-1 G-T2-2 G-T2-3 G-T2-FINAL"
  exit 1
fi

pass() { echo "PASS: $1"; }
fail() { echo "FAIL: $1"; ERR=1; }

ERR=0
TS="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
BUILD="$(sw_vers -buildVersion 2>/dev/null || echo unknown)"
PCI="unknown"
if [[ -f "${BASELINE}/inventory.json" ]]; then
  PCI=$(python3 -c "import json; print(json.load(open('${BASELINE}/inventory.json')).get('pci_device','unknown'))" 2>/dev/null || echo unknown)
fi

write_receipt() {
  local status="$1"
  local file="${GATES_DIR}/${GATE}.${status}"
  cat > "$file" <<EOF
{
  "gate_id": "${GATE}",
  "status": "${status}",
  "passed_at": "${TS}",
  "macos_build": "${BUILD}",
  "pci_device": "${PCI}"
}
EOF
  echo "Receipt: ${file}"
}

echo "=== Gate ${GATE} @ ${TS} ==="

case "$GATE" in
  P0-FINAL)
    bash "${REPO_ROOT}/scripts/capture-inventory.sh" >/dev/null || fail "inventory capture"
    bash "${REPO_ROOT}/scripts/verify-oclp-clean.sh" || fail "OCLP exclusion"
    if kextstat 2>/dev/null | grep -q AppleVTD; then
      pass "AppleVTD loaded"
    else
      fail "AppleVTD not loaded (set bcmc-disable-io-mapper or enable VT-d)"
    fi
    ;;
  G-T1-1)
    kextstat 2>/dev/null | grep -q bcmc || fail "BCMC not loaded"
    pass "BCMC loaded"
    csrutil status 2>/dev/null | grep -qi enabled || fail "SIP not enabled"
    pass "SIP enabled"
    ;;
  G-T1-2)
    ioreg -c AppleBCMWLANCore -l 2>/dev/null | grep -qi 'FirmwareLoaded.*Yes' || fail "FirmwareLoaded != Yes"
    pass "FirmwareLoaded=Yes"
    ;;
  G-T1-3)
    networksetup -listallhardwareports 2>/dev/null | grep -q Wi-Fi || fail "no Wi-Fi port"
    pass "Wi-Fi hardware port"
    ping -c 1 -t 3 8.8.8.8 &>/dev/null || fail "ping failed (associate to WPA2 first)"
    pass "network connectivity"
    ;;
  G-T1-4)
    ifconfig awdl0 &>/dev/null || fail "awdl0 missing"
    pass "awdl0 exists"
    log show --last 5m 2>/dev/null | grep -q 'awdl:1' || fail "no awdl:1 in logs"
    pass "WiFiCapability awdl:1"
    ;;
  G-T1-FINAL)
    pgrep -x wifip2pd &>/dev/null || fail "wifip2pd not running"
    pass "wifip2pd running"
    echo "Manual: verify bidirectional AirDrop before marking FINAL"
    ;;
  G-T2-1)
    kextstat 2>/dev/null | grep -qi bcawdl || fail "BCMCompanionAWDL not loaded"
    pass "BCMCompanionAWDL loaded"
    dmesg 2>/dev/null | grep -qE "AWDL \+ ranging gates forced ON|verification bypass installed" || fail "bcawdl hook log missing"
    pass "BCMCompanionAWDL hooks installed"
    ;;
  G-T2-2)
    ioreg -c AppleBCMWLANCore -l 2>/dev/null | grep -qi 'FirmwareLoaded.*Yes' || fail "FirmwareLoaded != Yes"
    pass "FirmwareLoaded=Yes"
    ;;
  G-T2-3)
    bash "$0" G-T1-3 || ERR=1
    bash "$0" G-T1-4 || ERR=1
    ;;
  G-T2-FINAL)
    bash "$0" G-T1-FINAL || ERR=1
    pgrep -x rapportd &>/dev/null || fail "rapportd not running"
    pass "rapportd running"
    ;;
  *)
    echo "Unknown gate: ${GATE}"
    exit 1
    ;;
esac

echo
if [[ "$ERR" -eq 0 ]]; then
  write_receipt pass
  exit 0
else
  write_receipt fail
  exit 1
fi
