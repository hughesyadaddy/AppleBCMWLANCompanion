# Bluetooth stack analysis

- Host: macOS 15.6.1 (24G90)
- Arch: arm64
- Generated: 2026-06-04T17:38:26Z

## Skip-firmware gate (version-independent — our kext target)

`WARN` skip-firmware string NOT found — Apple changed the gate; string swap needs revisiting.
    /etc/bluetool/SkipBluetoothAutomaticFirmwareUpdate
    /etc/bluetool/SkipBluetoothFirmwareBoot

## Transport / board-id gate

    FindTransportType -- Could not get board-id -- setting default transport to PCIe
    FindTransportType -- Could not get root IORegistry entry -- setting default transport to PCIe
    FindTransportType -- PCIe Transport
    FindTransportType -- UART Transport
    FindTransportType -- USB Transport
    transport-encoding

## Vendor / chipset-range checks (opcode-patch anchors — confirm vs BlueToolFixup)

    APPLE_VIRTUAL
    External Bluetooth dongle %s -- setting chipset to default BCM_4350C2 
    External Bluetooth dongle not found -- setting chipset to default APPLE_VIRTUAL 
    Found external Bluetooth dongle -- setting chipset to THIRD_PARTY_DONGLE
    MUC - enhancedFilterAcceptListSupported? %d chipset 0x%x, %d
    NVRAM setting for switching to external Bluetooth dongle is set to 'never' -- setting chipset to default BCM_4350C2 
    Received DeviceID for %: vid 0x%x pid 0x%x version 0x%x chipset 0x%x
    THIRD_PARTY_DONGLE
    [bm3_usb][Found_USB_Dongle] -- deviceClass (%d), idVendor = 0x%04x, idProduct = 0x%04x -- Not Broadcom (0x0A5C) nor CSR (0x0A12) 

## Continuity / AWDL coexistence (Handoff + AirDrop discovery)

    EnableAWDL
    SetAWDLActive arguments missing
    SharingContinuityScreen
    SpatialHandoffHome
    User forced enable AWDL transport !
    kWCMBTAWDLActive
    kWCMBTAWDLRTGActive
    updateRandomAddressContinuityAdvInstance:

## Shipped BT firmware blobs (no virtual firmware needed for these)

Count: 134 files in /usr/share/firmware/bluetooth

| Chip family | Example blob |
|---|---|
| 20702 | 20702_8289.dfu |
| 20703 | 20703_8290.dfu |
| BCM4350 | BCM4350-MiniDriver-uart.hex |
| BCM4355 | BCM4355-MiniDriver-uart.hex |
| BCM4364 | BCM4364B0-MiniDriver-uart.hex |
| BCM4377 | BCM4377B3_97.93.153_PCIE_Formosa_MFG_GEN_20230208_DEV.signed.bin |
| BCM4378 | BCM4378B1_22.5.539.3923_PCIE_macOS_AtlantisB_OS_MUR_20241009.bin |
| BCM4387 | BCM4387C2_22.5.614.3433_PCIE_macOS_HokkaidoES2_CLPC_OS_USI_20250129.bin |
| BCM4388 | BCM4388B0_20.1.168.504_PCIE_macOS_Willamette_Amami_CLPC_3ANT_OS_ES2p6-ES3_USI_20220302.bin |

## Recommendation

1. If skip-firmware gate present → our kext (-bccontbt) OR BlueToolFixup handles firmware-update bypass rootlessly.
2. Add NVRAM (7C436110-AB2A-4BBB-A880-FE41995C9F82): bluetoothExternalDongleFailed=00, bluetoothInternalControllerInfo=00*14.
3. Broadcom combo card: firmware already on disk → only transport+skip needed. Intel: add IntelBluetoothFirmware + IntelBTPatcher (Tahoe build).
4. Handoff needs Continuity-capable SMBIOS/board-id + rapportd. AirDrop additionally needs AWDL (Wi-Fi track).
