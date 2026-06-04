# OCLP legacy Wi-Fi + AirDrop path

Restores Apple's pre-Sonoma Broadcom stack on Tahoe 26.x. **Mutually exclusive with BCMC.**

## Prerequisites

- Genuine Apple Broadcom card: BCM943602CDP/CS, BCM94360CD/CS, Fenvi T919
- Device ID `14e4:43ba` (43602) or `14e4:43a0` (4360)
- Willing to relax SIP and apply root patches

## Recommended tool

Use **OpenCore Legacy Patcher** (OCLP-Plus / lzhoang2801 fork for Tahoe):

- https://github.com/YBronst/OCLP-Plus
- https://github.com/kgp-macPro/OCLP-lzhoang2801

In OCLP → Settings → SMBIOS: pick a model that natively had your card (e.g. `iMac17,1` for 43602).

## Root patches to apply (via OCLP)

| Patch | Purpose |
|-------|---------|
| Wi-Fi | Restores legacy IO80211 + AirPortBrcmNIC |
| System Volume | Allows modified system kexts |
| AMFI | Required for patched kexts |

OCLP handles kext extraction from a compatible macOS backup and installs to `/Library/Extensions` or EFI.

## Manual kext list (if not using OCLP GUI)

After patching, these should load (order matters):

```
1. Lilu.kext
2. AMFIPass.kext              (or amfi=0x80 boot-arg)
3. IOSkywalkFamily.kext       (legacy/downgraded copy from OCLP)
4. IO80211FamilyLegacy.kext
5. AirPortBrcmNIC.kext        (contains Apple AWDL firmware)
6. IO80211FamilyLegacy.kext/Contents/PlugIns/AirPortBrcm4360_Installer.kext  (if applicable)
```

Block vanilla `IOSkywalkFamily.kext` from loading (OCLP adds this automatically).

## NVRAM boot-args (typical)

```
-v amfi=0x80 ipc_control_port_options=0
```

## SIP

```
csr-active-config = 03080000   (or OCLP-recommended value)
```

SIP must be **partially disabled**.

## Remove BCMC artifacts

Before switching to this path:

- [ ] Remove `AppleBCMWLANCompanion.kext` from EFI
- [ ] Remove `bcmc-firmware-path` / `bcmc-firmware-hash` device properties
- [ ] Remove `wlan.pcie.detectsabotage=0` boot-arg
- [ ] Clean `/usr/local/share/firmware/wifi/` brcmfmac blobs (optional)

## Bluetooth (required for full Continuity)

AirDrop uses AWDL (Wi-Fi). Handoff also needs Bluetooth:

- Native Apple BT module on the combo card, **or**
- Intel BT + BlueToolFixup.kext + Bluetool.kext
- UART/PCIe BT patch per Dortania guide for your card

See `../continuity/README.md`.

## Verify after reboot

```bash
kextstat | grep -i "AirPortBrcm"
ifconfig awdl0
log show --last 5m --predicate 'eventMessage CONTAINS "WiFiCapability"'
```

Expected:

```
WiFiCapability: [awdl:1, ...]
awdl0: flags=... status: active
```

Test AirDrop: Finder → Go → AirDrop → should see nearby Apple devices.

## SMBIOS suggestions (43602 cards)

| Card | Suggested SMBIOS |
|------|------------------|
| BCM943602CDP | iMac17,1 or MacBookPro13,1 |
| BCM943602CS | iMac18,3 |
| BCM94360CD | iMac14,4 / MacBookPro11,1 |

Match board-id to a model Apple sold with the same Wi-Fi module.

## Troubleshooting

| Symptom | Fix |
|---------|-----|
| Wi-Fi works, no awdl0 | Re-apply OCLP Wi-Fi patch; check AirPortBrcmNIC loaded |
| awdl0 exists, no peers | BT not working; fix BlueToolFixup |
| Kernel panic on sleep | Known issue; try `darkwake=0` or disable sleep |
| OTA update breaks Wi-Fi | Re-run OCLP root patches after update |
