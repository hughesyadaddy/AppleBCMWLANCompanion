# Handoff / Universal Clipboard / Continuity (Bluetooth track)

> Deep RE of the BT firmware/Continuity gate (rootless, no OCLP) is in
> [`docs/BLUETOOTH-RE.md`](../../docs/BLUETOOTH-RE.md). Run `scripts/analyze-bt-stack.sh`
> on the target to dump your build's gate strings + shipped firmware. The lab kext
> adds `-bccontbt` (in-memory BlueTool firmware-gate neutralisation).

Works **independently** of whether you use BCMC or OCLP for Wi-Fi.

Handoff and Universal Clipboard use **Bluetooth + rapportd**, not AWDL.
Instant Hotspot discovery uses BLE. Sidecar and AirDrop need AWDL (Wi-Fi/AWDL track).

## Kexts (OpenCore → Kernel → Add)

Load order:

```
1. Lilu.kext
2. BlueToolFixup.kext
3. Bluetool.kext          (if needed for your BT chip)
4. BrcmPatchRAM.kext      (legacy Broadcom BT firmware)
5. BrcmFirmwareData.kext  (match your BT chip)
6. BrcmNonPatchRAM.kext   (if required by guide)
```

For native Apple combo cards (43602 with onboard BT): BrcmPatchRAM often sufficient.

For Intel AX200/AX210 + separate BT: follow Dortania Intel Bluetooth guide.

## Device properties

Add to your Bluetooth PCI/UART device path:

```xml
<key>bluetoothExternalDongleFailed</key>
<data>AA==</data>
<key>bluetoothInternalControllerInfo</key>
<data>AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=</data>
```

(Exact values vary by platform — use Hackintool or OCAT to export working values from a similar build.)

## SMBIOS

Spoof a Mac model that supports Continuity:

| Feature | Minimum SMBIOS examples |
|---------|-------------------------|
| Handoff | MacBookPro14,3, iMac18,3, iMacPro1,1 |
| Universal Clipboard | Same |
| Sidecar | Requires AWDL (OCLP Wi-Fi path) |
| AirDrop | Requires AWDL (OCLP Wi-Fi path) |

In OpenCore → PlatformInfo → Generic:

```
SystemProductName = iMac18,3    (example for 43602 era)
```

## NVRAM

Ensure these are not blocking Continuity:

```
boot-args: no `slide=`-related BT conflicts
```

Some boards need:

```
dk.e1000=0
```

(for Intel I219 Ethernet interfering with BT — board-specific)

## Post-install (on macOS)

Sign in to the same Apple ID on all devices. Enable:

System Settings → General → AirDrop & Handoff:
- [x] Allow Handoff between this Mac and your iCloud devices
- [x] Use Apple Watch to unlock apps and your Mac (optional)

## Verify

```bash
# Daemons
pgrep -l rapportd
pgrep -l bluetoothd

# BLE advertising
log show --last 5m --predicate 'process == "bluetoothd"' | grep -i handoff

# Continuity feature flags
defaults read ~/Library/Preferences/com.apple.coreservices.useractivityd.plist 2>/dev/null || true
```

On iPhone/iPad: Handoff should appear in app switcher when using the same Apple ID.

## What works with which Wi-Fi path

| Feature | BCMC (rootless) | OCLP (legacy) |
|---------|-----------------|---------------|
| Handoff | Yes (with BT fix) | Yes |
| Universal Clipboard | Yes | Yes |
| Instant Hotspot (discovery) | Partial | Yes |
| AirDrop | No | Yes |
| Sidecar | No | Yes |
| AirPlay receiver | No | Yes |

## References

- Dortania Wireless Buyers Guide: https://dortania.github.io/Wireless-Buyers-Guide/
- BlueToolFixup: https://github.com/acidanthera/BrcmPatchRAM
- OCLP Post-Install Root Patches (Wi-Fi + BT): https://github.com/dortania/OpenCore-Legacy-Patcher
