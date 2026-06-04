# AWDLEnabler — experiment harness for native AWDL on BCMC-driven Broadcom cards

This is the executable scaffold for the two experiments derived from the BCMC
static RE (see `../FINDINGS.md`). It is **research code**, not a finished kext.

## What it does
A one-route Lilu plugin that forces
`AppleBCMWLANChipManagerPCIe::setAWDLSupported(bool)` and `setRangingSupport(bool)`
to always be `true`. With AWDL advertised, the native Apple stack
(`AppleBCMWLANSkywalkInterface` / `Proximity` / `Infra`) should instantiate `awdl0`.

It only produces *working* AirDrop if the firmware behind the chip actually
implements the AWDL offload — which is why EXP-2 (Apple firmware swap) matters.

## Load order (critical)
`Lilu` → `AppleBCMWLANCompanion` (BCMC) → `AWDLEnabler`.
Add to OpenCore `Kernel > Add` after BCMC, or to `/L*/E*` with the same ordering.

## EXP-1 — gate flip, existing firmware (cheap signal, do first)
1. Working BCM43602 card under BCMC with the stock brcmfmac firmware.
2. Build this plugin against the Lilu SDK; install after BCMC.
3. Boot with `-liludbgall` and watch:
   - `awdl: AWDL + Ranging gate forced ON`
   - whether `ifconfig awdl0` now exists
   - in `log stream --predicate 'sender=="AppleBCMWLANCoreV3.0"'` whether the
     firmware rejects AWDL iovars (expected if brcmfmac lacks the offload).
4. Outcome tells you if the gate alone does anything before spending effort on firmware.

## EXP-2 — Apple 43602 firmware swap (the real shot)
BCM43602 was a genuine Apple chip (MacPro6,1 / iMac15,1), so Apple firmware WITH
AWDL exists for it.
1. Extract Apple's 43602 firmware + nvram from a Monterey `AirPortBrcmNIC.kext`
   (the last build that did AirDrop on 43602 natively) — keep it local, do not redistribute.
2. Point BCMC at it and synthesize provisioning via the DeviceProperties below.
3. Keep AWDLEnabler loaded. Look for `setupFirmware ... version=...` then `awdl0`,
   then attempt a real AirDrop.

### DeviceProperties template (OpenCore `DeviceProperties > Add`)
Replace `PciRoot(...)` with your card's path (see BCMC's GetWiFiDevicePath guide),
and fill OTP/hash from the real-module + extracted-firmware values.

```
PciRoot(0x0)/Pci(0x1c,0x0)/Pci(0x0,0x0)
    bcmc-firmware-path   = /usr/local/share/Firmware/Wifi/apple-bcm43602.trx   (String)
    bcmc-firmware-hash   = <sha256 hex of that file>                            (String)
    bcmc-chip-otp        = <fake Chip OTP bytes incl. valid MAC CIS tuple>      (Data)
    bcmc-user-otp        = <fake User OTP bytes>                                (Data)
    bcmc-srom-slide      = 0                                                    (Number)
    bcmc-default-country-code = US                                             (String)
```

`bcmc-chip-otp` / `bcmc-user-otp` are exactly the software-faked provisioning the
forum thread lacked (their `parseOTPData: Invalid OTP` fatal). CIS tuple format
(from the thread): `0x80, <len>, 0x19(=macaddr tag), <6 MAC bytes>, ...`.

## EXP-3 — if STA Wi-Fi crashes after AWDL comes up
The WPA fault is `AppleBCMWLANCore::configureManagementFrameProtection(uint)`
(BCMC-bridged; == the thread's `configureSecurityParams` crash). Attach KDK + a
second machine over KDP, break there, read the bad argument, and route it to a
valid value instead of disabling the function.

## Still requires hardware (cannot be done from a shell)
- a BCM43602 card, a test Mac, the matching Apple KDK, and a 2nd box for KDP.
This repo gives you the exact symbols, properties, and code to execute against.
