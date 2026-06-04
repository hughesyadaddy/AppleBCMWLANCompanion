# Rootless Bluetooth + Continuity (Tahoe) — no OCLP, no core-file edits

Goal: Broadcom (and Intel) Bluetooth working natively on macOS Tahoe via Lilu plugins +
OpenCore config only. Same model as the Wi-Fi side. SIP may be off; **no** OCLP root patches,
**no** modified system kexts.

## The actual gates (reverse-engineered from this Mac's `/usr/sbin/bluetoothd`, 24G90)

`bluetoothd` rejects a third-party / hackintosh BT controller at three points:

| # | Gate | Symptom | Rootless fix |
|---|------|---------|--------------|
| 1 | **Transport** — `FindTransportType` maps `board-id` → USB/UART/PCIe; unknown board-id → **PCIe default** (no device → crash loop) | "default transport to PCIe", BT never turns on | **Pick a USB-transport SMBIOS** (cleanest), or force USB: kext `-bccontbt`, or BlueToolFixup `-btlfxboardid` |
| 2 | **Vendor** — `[bm3_usb][Found_USB_Dongle]` requires VID `0x0A5C` (Broadcom) or `0x0A12` (CSR) | "Not Broadcom (0x0A5C) nor CSR (0x0A12)" | Genuine Broadcom card = passes natively. Odd dongle → BlueToolFixup `-btlfxallowanyaddr` |
| 3 | **Product/chipset** — product-name → chipset (`THIRD_PARTY_DONGLE` / `BCM_4350C2` / `APPLE_VIRTUAL`) | "unsupported USB Bluetooth device" | NVRAM `btlfx-product-name` + BlueToolFixup `-btlfxchipsetdetection` |

There is **no clean "force AWDL" toggle in bluetoothd** — AWDL/Continuity coexistence
(`kWCMBTAWDLActive`, `BSM_EVENT_AWDL_STATE_CHANGE`) is driven by the Wi-Fi stack. So AirDrop
still requires the **Wi-Fi/AWDL track** (`docs/APPLEBCMWLAN-RE-PLAN.md`). Handoff needs only BT + BLE.

## Firmware: dumped, not flashed

`/usr/share/firmware/bluetooth/` already ships 134 Apple BT blobs (20702/20703 `.dfu`,
4350/4355/4364 `.hex`, 4377/4378/4387/4388 PCIe `.bin`). RAMUSB dongles (BCM20702 etc.) that
need a per-boot upload use **BrcmPatchRAM3 + BrcmFirmwareData** (the dumped Windows `.hcd`
blobs, vendored in `kext/BrcmPatchRAM/`). Native Apple combo cards already have firmware.
**No chip needs flashing.**

## Decision tree (do the cheapest thing that works)

```
Genuine Broadcom combo card (43602/4360/4350 onboard BT over USB)?
 ├─ YES → map its USB endpoint as Internal (255), pick a USB-transport SMBIOS,
 │        set the 2 NVRAM keys → BT works with NO patch kext.
 │        (Only add BrcmPatchRAM3 if System Info shows firmware "4096" = upload failed.)
 └─ NO (USB dongle / BCM20702 / Intel):
      Broadcom dongle → BrcmPatchRAM3 + BrcmFirmwareData + BlueToolFixup (+ flags)
      Intel AX200/210  → IntelBluetoothFirmware + IntelBTPatcher (Tahoe fork)
```

## Kext load order (Kernel → Add)

```
1. Lilu.kext
2. BlueToolFixup.kext            (acidanthera ≥2.7.1; only if a gate still bites)
3. BrcmFirmwareData.kext         (Broadcom dongles needing upload)
4. BrcmPatchRAM3.kext            (Broadcom dongles needing upload)
5. BCMCompanionAWDL.kext         (optional: -bccontbt forces USB transport rootlessly)
```

Intel instead of 3/4: `IntelBluetoothFirmware.kext` + `IntelBTPatcher.kext`.

## NVRAM (add under both `Add` and `Delete`)

GUID `7C436110-AB2A-4BBB-A880-FE41995C9F82`:

```
bluetoothExternalDongleFailed    = 00                              (Data, 1 byte)
bluetoothInternalControllerInfo  = 0000000000000000000000000000    (Data, 14 bytes)
```

Product-name spoof (only for non-accepted dongles), GUID `4D1FDA02-38C7-4A6A-9CC6-4BCCA8B30102`:

```
btlfx-product-name = QkNNOTIwNzAyIEJsdWV0b290aCA0LjA=   ("BCM920702 Bluetooth 4.0")
```

If `nvram -p` ever shows `bluetoothExternalDongleFailed=%01`, run
`sudo nvram 7C436110-AB2A-4BBB-A880-FE41995C9F82:bluetoothExternalDongleFailed=%00 && sudo pkill bluetoothd`.

## boot-args

```
-bccontbt        # our kext: force bluetoothd FindTransportType → USB (unknown board-id)
                 # OR use BlueToolFixup -btlfxboardid instead; do not need both.
-btlfxallowanyaddr -btlfxchipsetdetection   # only with BlueToolFixup, for odd dongles
```

## SMBIOS (Continuity + USB transport)

Pick a model that (a) maps to USB transport and (b) supports Continuity:
`iMac18,3`, `MacBookPro14,3`, `iMacPro1,1`, `MacPro7,1`. Set in PlatformInfo → Generic.

## USB mapping

The BT endpoint **must** be a mapped port set to `Internal (255)` (USBMap/UTBMap). Tahoe also
removed `IOUSBFamily.kext`, so USB 2.0/EHCI dongles may need a working XHCI port instead.

## Verify

```bash
bash scripts/analyze-bt-stack.sh
system_profiler SPBluetoothDataType | grep -iE 'State|Chipset|Firmware'
log show --last boot --predicate 'process == "bluetoothd"' | grep -iE 'FindTransportType|Found_USB_Dongle'
pgrep -l bluetoothd rapportd        # Handoff needs rapportd
```

Handoff = BT up + Continuity SMBIOS + same Apple ID. AirDrop additionally needs `awdl0`
(Wi-Fi/AWDL track).
