#!/bin/bash
# P0-3: Verify no OCLP legacy Wi-Fi stack artifacts are loaded or configured.
# Usage: bash scripts/verify-oclp-clean.sh [config.plist]

set -euo pipefail

CONFIG="${1:-}"
ERRORS=0

check_kext() {
  local pattern="$1"
  local label="$2"
  if kextstat 2>/dev/null | grep -qiE "$pattern"; then
    echo "FAIL: ${label} loaded in kernel"
    ((ERRORS++)) || true
  else
    echo "PASS: ${label} not loaded"
  fi
}

echo "=== P0-3 OCLP Exclusion Check ==="
echo

check_kext 'AMFIPass' 'AMFIPass.kext'
check_kext 'AirPortBrcmNIC' 'AirPortBrcmNIC.kext'
check_kext '80211FamilyLegacy' 'IO80211FamilyLegacy.kext'

if kextstat 2>/dev/null | grep -q IOSkywalkFamily; then
  SKY_PATH=$(kextstat 2>/dev/null | grep IOSkywalkFamily | awk '{print $6}')
  if [[ "$SKY_PATH" != *"/System/Library/Extensions/"* ]]; then
    echo "FAIL: Non-system IOSkywalkFamily at ${SKY_PATH}"
    ((ERRORS++)) || true
  else
    echo "PASS: IOSkywalkFamily is system kext"
  fi
fi

if [[ -n "$CONFIG" && -f "$CONFIG" ]]; then
  echo
  echo "--- config.plist audit: ${CONFIG} ---"
  for bad in AMFIPass AirPortBrcmNIC IO80211FamilyLegacy; do
    if grep -q "$bad" "$CONFIG"; then
      echo "FAIL: ${bad} referenced in config.plist"
      ((ERRORS++)) || true
    fi
  done
fi

echo
if [[ "$ERRORS" -eq 0 ]]; then
  echo "P0-3 PASS"
  exit 0
else
  echo "P0-3 FAIL (${ERRORS} issue(s))"
  exit 1
fi
