# Track B — BCM4388 (14e4:4434)

**Blocked until** `artifacts/gates/G-T1-FINAL.pass` exists or `artifacts/gates/waiver-4388-only.json` is recorded.

## Steps

1. Build `BCMCompanionAWDL.kext` (see `kext/BCMCompanionAWDL/`)
2. `sudo bash scripts/install-firmware-4388.sh /path/to/tahoe-4388-bundle`
3. Apply `tier2-companion.plist.snippet` to OpenCore DeviceProperties
4. Add BCMCompanionAWDL to Kernel → Add after BCMC
5. `sudo bash scripts/run-gate.sh G-T2-1` through `G-T2-FINAL`

BCMC does not probe `pci14e4,4434` today — coordinate upstream 4434 personality or document device-id spoof in `inventory.json` before boot.
