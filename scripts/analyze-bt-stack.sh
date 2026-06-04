#!/bin/bash
# analyze-bt-stack.sh — reverse-engineer the local macOS Bluetooth firmware/Continuity gate.
# Run on the TARGET machine (ideally Tahoe). Read-only. Writes a report to analysis/.
#
# Purpose: BlueToolFixup's opcode patches (vendor/chipset/nvram) drift per macOS build
# (this is what broke BLE on 26.4 beta). This tool reports, for YOUR exact build:
#   - which BT firmware blobs ship on disk (so you know no "virtual firmware" is needed)
#   - whether the version-independent skip-firmware string gate is present (our kext target)
#   - the chipset-range / vendor-check anchor strings so you can confirm/derive opcodes
#
# Usage: bash scripts/analyze-bt-stack.sh

set -euo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${REPO}/analysis/bt-stack-$(sw_vers -buildVersion 2>/dev/null || echo unknown).md"
BLUETOOL="/usr/sbin/BlueTool"
BTD="/usr/sbin/bluetoothd"
FWDIR="/usr/share/firmware/bluetooth"
mkdir -p "${REPO}/analysis"

sect() { printf '\n## %s\n\n' "$1" >> "$OUT"; }
line() { printf '%s\n' "$1" >> "$OUT"; }

: > "$OUT"
line "# Bluetooth stack analysis"
line ""
line "- Host: $(sw_vers -productName 2>/dev/null) $(sw_vers -productVersion 2>/dev/null) ($(sw_vers -buildVersion 2>/dev/null))"
line "- Arch: $(uname -m)"
line "- Generated: $(date -u +%Y-%m-%dT%H:%M:%SZ)"

sect "Skip-firmware gate (version-independent — our kext target)"
if [[ -x "$BLUETOOL" ]]; then
  if strings -a "$BLUETOOL" | grep -q 'SkipBluetoothAutomaticFirmwareUpdate'; then
    line '`OK` /etc/bluetool/SkipBluetoothAutomaticFirmwareUpdate present → cs_validate string swap will work (-bccontbt).'
  else
    line '`WARN` skip-firmware string NOT found — Apple changed the gate; string swap needs revisiting.'
  fi
  strings -a "$BLUETOOL" | grep -E 'SkipBluetooth(Automatic)?Firmware' | sed 's/^/    /' >> "$OUT" || true
else
  line "BlueTool not found at $BLUETOOL"
fi

sect "Transport / board-id gate"
[[ -x "$BTD" ]] && strings -a "$BTD" | grep -iE 'transport-encoding|FindTransportType|Could not get board-id' | sort -u | sed 's/^/    /' >> "$OUT" || true

sect "Vendor / chipset-range checks (opcode-patch anchors — confirm vs BlueToolFixup)"
[[ -x "$BTD" ]] && strings -a "$BTD" | grep -iE 'Not Broadcom \(0x0A5C\)|THIRD_PARTY_DONGLE|APPLE_VIRTUAL|default BCM_4350C2|chipset 0x' | sort -u | sed 's/^/    /' >> "$OUT" || true

sect "Continuity / AWDL coexistence (Handoff + AirDrop discovery)"
[[ -x "$BTD" ]] && strings -a "$BTD" | grep -iE 'EnableAWDL|SetAWDLActive|User forced enable AWDL|SpatialHandoffHome|SharingContinuityScreen|updateRandomAddressContinuity|kWCMBTAWDL' | sort -u | sed 's/^/    /' >> "$OUT" || true

sect "Shipped BT firmware blobs (no virtual firmware needed for these)"
if [[ -d "$FWDIR" ]]; then
  line "Count: $(ls "$FWDIR" | wc -l | tr -d ' ') files in $FWDIR"
  line ""
  line '| Chip family | Example blob |'
  line '|---|---|'
  for fam in 20702 20703 BCM4350 BCM4355 BCM4364 BCM4377 BCM4378 BCM4387 BCM4388; do
    ex=$(ls "$FWDIR" 2>/dev/null | grep -i "$fam" | head -1)
    [[ -n "$ex" ]] && line "| $fam | $ex |"
  done
else
  line "No $FWDIR (Intel-only system: use IntelBluetoothFirmware to upload instead)."
fi

sect "Recommendation"
line "1. If skip-firmware gate present → our kext (-bccontbt) OR BlueToolFixup handles firmware-update bypass rootlessly."
line "2. Add NVRAM (7C436110-AB2A-4BBB-A880-FE41995C9F82): bluetoothExternalDongleFailed=00, bluetoothInternalControllerInfo=00*14."
line "3. Broadcom combo card: firmware already on disk → only transport+skip needed. Intel: add IntelBluetoothFirmware + IntelBTPatcher (Tahoe build)."
line "4. Handoff needs Continuity-capable SMBIOS/board-id + rapportd. AirDrop additionally needs AWDL (Wi-Fi track)."

echo "Report written: $OUT"
cat "$OUT"
