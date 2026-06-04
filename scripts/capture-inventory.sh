#!/bin/bash
# P0-1: Hardware/software inventory → artifacts/baseline/inventory.json

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${REPO_ROOT}/artifacts/baseline/inventory.json"
mkdir -p "$(dirname "$OUT")"

VENDOR=""
DEVICE=""
DEVICE_HEX=""
SIP="false"
MACOS="$(sw_vers -productVersion 2>/dev/null || echo unknown)"
BUILD="$(sw_vers -buildVersion 2>/dev/null || echo unknown)"
TRACK="unknown"

if command -v ioreg &>/dev/null; then
  while IFS= read -r line; do
    if [[ "$line" =~ \"vendor-id\"\ =\ (0x[0-9a-fA-F]+) ]]; then
      VENDOR="${BASH_REMATCH[1]}"
    fi
    if [[ "$line" =~ \"device-id\"\ =\ (0x[0-9a-fA-F]+) ]] && [[ "$VENDOR" == "0x14e4" ]]; then
      DEVICE_HEX="${BASH_REMATCH[1]}"
      DEVICE=$((DEVICE_HEX))
      break
    fi
  done < <(ioreg -l -p IOService -w0 -r -c IOPCIDevice 2>/dev/null || true)
fi

if csrutil status 2>/dev/null | grep -qi "enabled"; then
  SIP="true"
fi

case "${DEVICE:-}" in
  17338|0x43ba) TRACK="A" ;;
  17556|0x4434) TRACK="B" ;;
  *) TRACK="unknown" ;;
esac

TS="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"

cat > "$OUT" <<EOF
{
  "pci_vendor": "${VENDOR:-null}",
  "pci_device": "${DEVICE_HEX:-null}",
  "macos_version": "${MACOS}",
  "macos_build": "${BUILD}",
  "sip_enabled": ${SIP},
  "track": "${TRACK}",
  "timestamp_iso8601": "${TS}"
}
EOF

echo "=== P0-1 Inventory ==="
cat "$OUT"
echo
if [[ "$TRACK" == "unknown" && -n "${DEVICE_HEX}" ]]; then
  echo "STOP: pci_device ${DEVICE_HEX} not in plan scope (43ba or 4434 only)"
  exit 2
fi
