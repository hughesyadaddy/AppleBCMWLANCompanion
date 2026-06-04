# Phase Gates

Deterministic gate sequence for SIP-on AWDL stack. Run on hackintosh after boot.

## P0 — Prerequisites

| Step | Script | Gate |
|------|--------|------|
| Inventory | `bash scripts/capture-inventory.sh` | Track A (43ba) or B (4434) |
| Baseline | `sudo bash scripts/capture-baseline.sh /Volumes/EFI/EFI/OC` | Files in `artifacts/baseline/` |
| OCLP clean | `bash scripts/verify-oclp-clean.sh [config.plist]` | Exit 0 |
| P0 final | `sudo bash scripts/run-gate.sh P0-FINAL` | `artifacts/gates/P0-FINAL.pass` |

## Track A — BCM43602 (+ BCMCompanionAWDL AWDL gate)

| Step | Action | Gate |
|------|--------|------|
| T1-A-1 | `sudo bash scripts/extract-apple-firmware-43602.sh /path/to/AirPortBrcmNIC.kext` | Manifest in `artifacts/firmware/` |
| T1-A-1b | Copy `build/Release/BCMCompanionAWDL.kext` to EFI | x86_64 Mach-O |
| T1-A-2 | Apply `opencore/bcmc/tier1-apple-firmware.plist.snippet` | boot-args: `-v wlan.pcie.detectsabotage=0 -bcawdl43602` |
| T1-A-3 | Cold boot | `run-gate.sh G-T1-1` … `G-T1-4` |
| T1-A-4 | Continuity kexts | `opencore/continuity/` |
| Done | Bidirectional AirDrop | `run-gate.sh G-T1-FINAL` |

## Track B — BCM4388 (blocked until G-T1-FINAL or waiver)

| Step | Action | Gate |
|------|--------|------|
| T2-B-1 | Build `kext/BCMCompanionAWDL` → `build/Release/BCMCompanionAWDL.kext` | x86_64 Mach-O |
| T2-B-2 | `sudo bash scripts/install-firmware-4388.sh /path/to/bundle` | 4 files + manifest |
| T2-B-3 | Apply `opencore/bcm4388/tier2-companion.plist.snippet` | Kext order: Lilu → BCMC → BCMCompanionAWDL |
| T2-B-4 | Cold boot | `run-gate.sh G-T2-1` … `G-T2-FINAL` |

## Rollback

- Boot-arg `-bcmcoff` or restore `artifacts/baseline/config.plist.pre-change`
- Track B: remove BCMCompanionAWDL; `install-firmware-4388.sh --uninstall`
