# Bluetooth + Continuity RE (rootless, no OCLP, no core-file edits)

Goal: Broadcom/Intel BT native on Tahoe for **Handoff** + **AirDrop discovery** via Lilu kexts +
OpenCore config only. SIP may be off. Same model as the Wi-Fi side: don't modify Apple files —
patch the gate in memory / provision via NVRAM.

> **Correction (this revision):** the older design keyed on swapping the string
> `/etc/bluetool/SkipBluetoothAutomaticFirmwareUpdate`. That string **no longer exists** on
> 24G90/Tahoe (confirmed by binary analysis below), and the swap was never actually implemented
> in the kext. The real, current gates and the working rootless fix are documented here.

## How BT comes up (RE of `/usr/sbin/bluetoothd`, macOS 15.6.1 / 24G90, universal x86_64+arm64e)

Since Monterey the control plane is userspace `bluetoothd`. It rejects a hackintosh/third-party
controller at three points, all found directly in the binary:

### Gate 1 — Transport (`FindTransportType`)
Reads `board-id` from `IODeviceTree:/`, compares against a **USB board-id table** (14 entries)
then a **UART table** (27 entries); anything else → **PCIe default**. Return enum: `USB=0, UART=3, PCIe=7`.
x86_64 default-return site (verified):
```
0x1217ae  bb 07 00 00 00   movl $0x7,%ebx     ; PCIe
0x1217b3  eb 25            jmp  epilogue
```
A hackintosh board-id is in neither table → PCIe → no device → crash loop.
**Fix (cheapest→most invasive):** pick a USB-transport SMBIOS · our kext `-bccontbt` (patch `07`→`00`) · BlueToolFixup `-btlfxboardid`.

### Gate 2 — Vendor (`[bm3_usb][Found_USB_Dongle]`)
Requires USB VID `0x0A5C` (Broadcom) or `0x0A12` (CSR); logs
`-- Not Broadcom (0x0A5C) nor CSR (0x0A12)` and rejects otherwise.
**Fix:** genuine Broadcom card passes natively; odd dongle → BlueToolFixup `-btlfxallowanyaddr`.

### Gate 3 — Product/chipset
Product name → chipset enum (`THIRD_PARTY_DONGLE` / default `BCM_4350C2` / `APPLE_VIRTUAL`);
NVRAM "switch to external dongle = never" forces default.
**Fix:** NVRAM `btlfx-product-name` + BlueToolFixup `-btlfxchipsetdetection`.

### Not a gate — AWDL coexistence
`EnableAWDL`, `SetAWDLActive`, `kWCMBTAWDLActive`, `BSM_EVENT_AWDL_STATE_CHANGE`,
`User forced enable AWDL transport !` are BT↔Wi-Fi **coexistence** signals driven by the Wi-Fi
stack — **not** a switch that turns AirDrop on. AirDrop still needs the AWDL/Wi-Fi track
(`docs/APPLEBCMWLAN-RE-PLAN.md`). Handoff needs only BT + BLE.

## Firmware is dumped, never flashed

`/usr/share/firmware/bluetooth/` ships 134 Apple blobs (20702/20703 `.dfu`, 4350/4355/4364
`.hex`, 4377/4378/4387/4388 PCIe `.bin`). RAMUSB dongles that need a per-boot upload use
**BrcmPatchRAM3 + BrcmFirmwareData** (Windows-extracted `.hcd`, vendored in `kext/BrcmPatchRAM/`).
Native Apple combo cards already carry firmware. **No chip is flashed.**

## The prototype kext (`BCMCompanionAWDL.kext`, boot-arg `-bccontbt`)

Uses Lilu's userspace patcher (`onProcLoad` + `BinaryModInfo`) on `/usr/sbin/bluetoothd`:
forces `FindTransportType`'s PCIe default → USB (`bb 07…` → `bb 00…`, x86_64). This is the single
most important gate for a hackintosh with an unlisted board-id. Re-derive per build:
```
bash scripts/derive-bt-transport-patch.sh x86_64
```
Vendor/product opcode patches stay BlueToolFixup's maintained job — we don't duplicate them.

## Recommended rootless stack (Tahoe)

Full config + decision tree: `opencore/bluetooth/`. Summary:

```
Lilu → [BlueToolFixup] → [BrcmFirmwareData + BrcmPatchRAM3 | IntelBluetoothFirmware + IntelBTPatcher] → BCMCompanionAWDL(-bccontbt)
```
NVRAM `7C436110-AB2A-4BBB-A880-FE41995C9F82`: `bluetoothExternalDongleFailed=00`,
`bluetoothInternalControllerInfo=00*14`. USB BT endpoint mapped `Internal (255)`.
Continuity SMBIOS (USB transport + Handoff): `iMac18,3` / `MacBookPro14,3` / `iMacPro1,1`.

## Handoff vs AirDrop

| Feature | Transport | Needs |
|---------|-----------|-------|
| Handoff / Universal Clipboard / Instant Hotspot | BLE only | BT up + Continuity SMBIOS + rapportd |
| AirDrop / Sidecar / AirPlay-to-Mac | AWDL + BLE | above + Wi-Fi/AWDL track |

Bank Handoff first — it needs only the BT track.

## Verify

```bash
bash scripts/analyze-bt-stack.sh
system_profiler SPBluetoothDataType | grep -iE 'State|Chipset|Firmware'
log show --last boot --predicate 'process=="bluetoothd"' | grep -iE 'FindTransportType|Found_USB_Dongle'
pgrep -l bluetoothd rapportd
```

## Card matrix

| BT controller | Rootless BT? | Notes |
|---------------|--------------|-------|
| Broadcom combo (43602/4360/4350 onboard, USB) | Yes | USB map + USB-transport SMBIOS; often zero patches |
| Fenvi T919 / DW1830 | Yes | usually just works |
| Broadcom USB dongle (BCM20702) | Yes | BrcmPatchRAM3 + BrcmFirmwareData + BlueToolFixup flags |
| Intel AX200/210/211 | Yes | IntelBluetoothFirmware + IntelBTPatcher (Tahoe fork) |
| CSR clones | partial | avoid for Continuity |
