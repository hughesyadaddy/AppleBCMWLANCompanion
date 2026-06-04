# BCMC rootless path — OpenCore config fragments

SIP-on Wi-Fi via [AppleBCMWLANCompanion](https://github.com/0xFireWolf/AppleBCMWLANCompanion).

## Track A (BCM43602) — AWDL via Apple firmware swap

**Preferred path for AirDrop with SIP on.** No companion kext.

1. P0 gates: `docs/PHASE-GATES.md`
2. Extract Apple firmware (not brcmfmac):
   ```bash
   sudo bash scripts/extract-apple-firmware-43602.sh /path/to/AirPortBrcmNIC.kext
   ```
3. Apply `tier1-apple-firmware.plist.snippet` (paste hash from extract script)
4. Do **not** set `bcmc-fake-chip-number` (keep default 4364 camouflage)

## Kext load order (Kernel → Add)

```
1. Lilu.kext
2. AppleBCMWLANCompanion.kext
```

Track A: **no** BCMCompanionAWDL, AMFIPass, AirPortBrcmNIC, IO80211FamilyLegacy.

## Boot-args

```
-v wlan.pcie.detectsabotage=0
```

## SIP

```
csr-active-config = 00000000
```

## Legacy brcmfmac-only (Wi-Fi, no AWDL)

`device-properties-43602.plist.snippet` + `install-firmware.sh 43602`

## Verify

```bash
sudo bash scripts/run-gate.sh G-T1-1
sudo bash scripts/validate-setup.sh
```
