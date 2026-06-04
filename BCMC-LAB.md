# BCMC-Lab

Toolkit for **SIP-on Broadcom Wi-Fi + AWDL/AirDrop** on macOS Tahoe hackintoshes via AppleBCMWLANCompanion.

## Paths

| Path | Hardware | AirDrop | SIP | Folder |
|------|----------|---------|-----|--------|
| **Track A** | BCM43602 `14e4:43ba` | Yes (Apple firmware) | On | `opencore/bcmc/tier1-apple-firmware.plist.snippet` |
| **Track B** | BCM4388 `14e4:4434` | Experimental | On | `opencore/bcm4388/` + `BCMCompanionAWDL.kext` |
| OCLP legacy | 43602/4360 | Yes | Off | `opencore/oclp-airdrop/` |

BCMC and OCLP Wi-Fi patches are **mutually exclusive**.

## Quick start (Track A)

On hackintosh:

```bash
bash scripts/capture-inventory.sh
sudo bash scripts/capture-baseline.sh /Volumes/EFI/EFI/OC
bash scripts/verify-oclp-clean.sh /Volumes/EFI/EFI/OC/config.plist
sudo bash scripts/extract-apple-firmware-43602.sh /path/to/AirPortBrcmNIC.kext
# Apply opencore/bcmc/tier1-apple-firmware.plist.snippet
sudo bash scripts/run-gate.sh G-T1-1   # after reboot
sudo bash scripts/validate-setup.sh
```

Full gate sequence: `docs/PHASE-GATES.md`

## Build companion kext (lab Mac)

```bash
bash scripts/build-bcawdl.sh
# Output: build/Release/BCMCompanionAWDL.kext (x86_64)
# Track A: add -bcawdl43602 to boot-args
# Track B: default hooks (4388 verification bypass)
```

## Firmware bundle (this Mac / any loaded Apple Wi-Fi)

```bash
bash scripts/bundle-firmware-from-system.sh
# → artifacts/firmware/bundle-<version>/ + bcmc-firmware-hash hint
```

## Bluetooth + Handoff (rootless, no OCLP)

```bash
bash scripts/analyze-bt-stack.sh              # RE the local bluetoothd gates
bash scripts/derive-bt-transport-patch.sh     # confirm/re-derive the USB-transport patch
```

- Plan + gate map: `docs/BLUETOOTH-RE.md`
- OpenCore stack + decision tree: `opencore/bluetooth/`
- Kext: `BCMCompanionAWDL.kext` boot-arg `-bccontbt` forces `bluetoothd` transport → USB.
  Handoff works on the BT track alone; AirDrop additionally needs the Wi-Fi/AWDL track.

## Bluetooth + Continuity (Handoff / AirDrop discovery)

Rootless, no OCLP. RE + plan: `docs/BLUETOOTH-RE.md`.

```bash
bash scripts/analyze-bt-stack.sh   # dump BT gate strings + shipped firmware for your build
```

The companion kext adds `-bccontbt` (in-memory BlueTool firmware-gate swap). Stack with
acidanthera BlueToolFixup (opcode/transport) + BrcmPatchRAM3 (Broadcom) or
IntelBluetoothFirmware (Intel).

## Repo layout

```
scripts/          capture-inventory, run-gate, extract-apple-firmware-43602, build-bcawdl
opencore/bcmc/    Track A OpenCore fragments
opencore/bcm4388/ Track B OpenCore fragments
kext/BCMCompanionAWDL/  Track B Lilu plugin source
build/Release/    Built kext output
artifacts/        Gate receipts, firmware manifests (not binaries)
corpus/bcmc-decompile/  BCMC binary RE reference
docs/PHASE-GATES.md     Execution checklist
```
