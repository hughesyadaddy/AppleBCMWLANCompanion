# AWDL reverse-engineering notes

For the "rootless BCMC + AirDrop" research track only. Not needed for the OCLP path.

## Why BCMC has no AWDL today

From upstream `Issues.md`:

> The current Wi-Fi driver offloads AWDL to firmware. Open brcmfmac firmware has no AWDL offload.

BCMC v1.1.0 binary analysis confirms the Lilu plugin **does** intercept chip capability setup:

```
__ZN27AppleBCMWLANChipManagerPCIe16setAWDLSupportedEb
```

So the companion can tell the native driver "AWDL is supported" — but without firmware that actually performs channel-hopping offload, `awdl0` will not function.

## BCMC hook surface (from kext strings)

| Bridge class | Purpose |
|--------------|---------|
| `AppleBCMWLANChipManagerPCIeBridge` | Chip identity, OTP injection, **`setAWDLSupported`** |
| `AppleBCMWLANCommanderBridge` | iovar/ioctl command path to firmware |
| `AppleBCMWLANPCIeSkywalk*Bridge` | Skywalk TX/RX packet path (DMA) |
| `IOSkywalkPacketBridge` | Skywalk packet metadata |
| `ClassInterceptor` | Lilu route requests for IO80211FamilyV2 |

Camouflage defaults (device properties):

- `bcmc-fake-chip-number` → 4364 (`0C110000`)
- `bcmc-module-instance` → `lanai`
- `bcmc-chip-otp` / `bcmc-user-otp` → BCM4364 OTP blobs

## Research hypothesis order

1. **Apple firmware swap** — Point `bcmc-firmware-path` at Apple's AWDL-capable blob extracted from legacy `AirPortBrcmNIC.kext` (local use only; do not redistribute). Test whether native driver accepts AWDL iovars.
2. **Force AWDL flag** — With Apple firmware loaded, verify `setAWDLSupported(true)` creates `awdl0` via IORegistry.
3. **Skywalk nexus** — If `awdl0` appears but AirDrop fails, trace `AppleBCMWLANProximityInterface` / `wifip2pd` XPC with Frida.
4. **KDK static analysis** — Download matching Kernel Debug Kit; diff `IO80211FamilyV2` AWDL peer manager symbols vs Monterey legacy.

## Corpus to collect (on a real Mac or extracted IPSW)

```
/System/Library/Extensions/IO80211FamilyV2.kext
/System/Library/Extensions/IOSkywalkFamily.kext
/System/Library/Extensions/AppleBCMWLANCore.kext
/System/Library/Extensions/AppleBCMWLANBusInterfacePCIe.kext
/usr/libexec/wifid
/usr/libexec/wifip2pd
/usr/libexec/sharingd
```

Legacy reference (Monterey IPSW or OCLP cache):

```
IO80211FamilyLegacy.kext
AirPortBrcmNIC.kext  → Contents/Resources/*.trx / *.clmb
```

## Dynamic debug commands

```bash
# AWDL interface
ifconfig awdl0
ioreg -c AppleBCMWLANProximityInterface -l

# Capability publish (expect awdl:1 on success)
log show --last 5m --predicate 'eventMessage CONTAINS "WiFiCapability"'

# Daemon trace
log stream --predicate 'process == "wifip2pd" OR process == "sharingd"'

# BCMC boot
sudo dmesg | grep bcmc
kextstat | grep -E 'bcmc|BCMWLAN|80211|Skywalk'
```

## Realistic outcome

| Goal | Effort | Status |
|------|--------|--------|
| AirDrop on 43602 + OCLP | Hours | **Working** (community) |
| Handoff via BLE | Hours | **Working** (BlueToolFixup) |
| BCMC + AWDL rootless | Months | **Open** |
| 4377/4387 on PC | Months+ | **Blocked** (T2 firmware load) |
