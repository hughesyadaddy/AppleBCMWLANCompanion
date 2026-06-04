#!/bin/bash
# derive-bt-transport-patch.sh
# Re-derive the bluetoothd FindTransportType "force USB" byte patch for THIS build.
#
# The kext (-bccontbt) ships bytes verified on macOS 15.6.1 (24G90) x86_64. If a future
# build shifts them, run this on the target machine to get the new find/replace for
# BCMCompanionAWDL.cpp (kBtTransportFind / kBtTransportReplace).
#
# Usage: bash scripts/derive-bt-transport-patch.sh [arch]   (arch: x86_64 | arm64e)

set -euo pipefail
ARCH="${1:-x86_64}"
BTD="/usr/sbin/bluetoothd"
[[ -x "$BTD" ]] || { echo "ERROR: $BTD not found"; exit 1; }

echo "=== bluetoothd FindTransportType patch derivation ($ARCH) ==="
sw_vers 2>/dev/null | tr '\n' ' '; echo

DIS="$(mktemp)"
trap 'rm -f "$DIS"' EXIT
otool -arch "$ARCH" -tvj "$BTD" 2>/dev/null > "$DIS" || { echo "otool failed for $ARCH"; exit 1; }

# Find the PCIe-Transport return site: the movl $0x7,%ebx that precedes the epilogue jmp,
# located just before the "USB Transport" string load. We anchor on the imm 0x7 + short jmp.
echo
echo "--- transport-return sites (look for movl \$0x7 = PCIe, \$0x0 = USB, \$0x3 = UART) ---"
grep -nE 'movl\s+\$0x[037], %ebx|FindTransportType -- (USB|UART|PCIe) Transport' "$DIS" | sed 's/^/  /' | tail -20

echo
echo "--- PCIe default-return site: 'movl \$0x7,%ebx' (bb07000000) IMMEDIATELY followed by a short jmp (eb XX) ---"
# The real FindTransportType PCIe return is the only bb07000000 whose next instruction is
# a short jmp to the epilogue. Disambiguate by requiring eb on the following line.
FOUND=""
while IFS= read -r m; do
  LN=$(echo "$m" | cut -d: -f1)
  NEXT=$(sed -n "$((LN+1))p" "$DIS")
  JMPB=$(echo "$NEXT" | grep -oE '\seb[0-9a-f]{2}\s' | tr -d ' ' | head -1 || true)
  if [[ -n "$JMPB" ]]; then
    echo "  site: $m"
    echo "  next: $NEXT"
    TRAIL=$(printf 'EB %s' "$(echo "$JMPB" | sed 's/^eb//' | tr 'a-f' 'A-F')")
    echo
    echo "  find:    BB 07 00 00 00 ${TRAIL}"
    echo "  replace: BB 00 00 00 00 ${TRAIL}"
    echo "  (PCIe transport enum 7 -> USB transport enum 0)"
    FOUND=1
    break
  fi
done < <(grep -nE '\sbb07000000\s' "$DIS")
if [[ -z "$FOUND" ]]; then
  echo "  No 'bb07000000' followed by a short jmp found for $ARCH."
  echo "  Inspect the transport-return sites above and update kBtTransportFind/Replace manually."
fi
