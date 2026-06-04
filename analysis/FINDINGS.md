# AppleBCMWLANCompanion (BCMC) v1.1.0 — Static RE Findings & AWDL Engineering Spec

Source: decompiled `science.firewolf.bcmc` kext (x86_64), built vs macOS 15.5 SDK, min 14.6.
Method: Info.plist + `nm`/`strings` symbol mining. Read-only. No system files touched.

---

## 1. Architecture (confirmed)

BCMC is a **Lilu plugin** (`OSBundleLibraries: as.vit9696.Lilu 1.4.7`) with three IOKit personalities:

| Personality | Bundle ID it CLAIMS | Matches | Purpose |
|---|---|---|---|
| `80211PCI-BCM` | `com.apple.driver.AppleBCMWLANBusInterfacePCIeMac` | `pci14e4,43ba` (BCM43602), `pci14e4,43a3` (BCM4350) | makes Apple's bus driver bind to non-native cards |
| `80211PCI-OLY` | `com.apple.driver.AppleOLYHALMac` | same | satisfies the OLYHAL platform/GPIO layer in software |
| `AppleBCMWLANCompanion` | `science.firewolf.bcmc` (IOResources) | early nub | the Lilu plugin entrypoint |

So BCMC = **the productized version of CaseySJ's 3 kext-injectors + SSDT**, plus a runtime patcher.

It patches Apple's driver via Lilu `KernelPatcher::solveSymbol` + `routeMultiple` + `findAndReplaceWithMask`, dispatched through ~30 **Bridge** classes (each `XxxBridge::processClass` registers routes for the matching Apple class).

## 2. The "virtual SROM / virtual T2" — already built

`AppleBCMWLANChipConfigurator` reads the chip and feeds Apple's `AppleBCMWLANChipManagerPCIe` every parameter via explicit setters. Confirmed setters include:

- Identity: `setChipNumber`, `setOTPCoreID`, `setCoreIDTable`, `setSROMVersion`, `setSROMSignature`
- Memory/backplane: `setMemoryRAMAddress`, `setBackplaneWindows`, `setHMAPBaseAddress`, `setCoreRegionList`, `setWrapperRegionList`, `setUCodeRegionInfo`
- Provisioning: `setChipProvisioningData`, `setSROMoffsetMacAddress`, `setSROMoffsetSKU`, `readChipProvisioningData`
- **Capabilities (THE GATES): `setAWDLSupported(bool)`, `setRangingSupport(bool)`, `setHMAPSupported(bool)`, `setPTMSupport(bool)`, `setMultiFunctionChip(bool)`**
- Workarounds: `setASPMWorkaround`, `setCacheCoherency`, `setBootMSIUnsupported`, `setPowerControlRequired`, `setTrapBeforeFLRUnSupported`

Firmware pipeline (the part the forum thread fought for weeks):
`requestFirmware()` → `awaitFirmware()` → `readSROM()/readSROMFromSPROM()/readSROMFromRegisters()` → `dumpEROM()` (enumeration ROM core discovery) → `loadChipImage()` → `createFirmwarePCIeIPC()`.
SHA256 of firmware is verified (`_SHA256_Init/Update/Final`) against `bcmc-firmware-hash`.

## 3. Software provisioning injection — ALREADY EXPOSED as device properties

These `bcmc-*` keys are read from the injected IOPCIDevice properties (DeviceProperties / SSDT):

| Property | Meaning |
|---|---|
| `bcmc-firmware-path` | path to firmware blob |
| `bcmc-firmware-hash` | SHA256 to verify it |
| `bcmc-chip-otp` | **inject fake Chip OTP bytes** |
| `bcmc-user-otp` | **inject fake User OTP bytes** |
| `bcmc-srom-slide` | SROM offset adjustment |
| `bcmc-fake-chip-number` | **force a different chip number** |
| `bcmc-module-instance`, `bcmc-default-country-code`, `bcmc-enable-auto-country` | module id / regulatory |

=> The "fake the Apple blob in software" idea is **already implemented**: `bcmc-chip-otp` + `bcmc-user-otp` synthesize the OTP that the thread's cards lacked (their `parseOTPData: Invalid OTP` / `unable to obtain MAC address` fatal errors). No OTP burning needed.

## 4. THE AWDL GATE (key result)

AWDL on/off in Apple's driver = **`AppleBCMWLANChipManagerPCIe::setAWDLSupported(bool)`** (mangled `__ZN27AppleBCMWLANChipManagerPCIe16setAWDLSupportedEb`). Companion: `setRangingSupport(bool)`.

When AWDL is true, the bus driver publishes `WiFiCapability: [awdl:1, ranging:1]` (seen verbatim in the forum logs at `attachPCIeBusGated@3967`), and `AppleBCMWLANSkywalkInterfaceBridge` / `ProximityInterfaceBridge` / `InfraProtocolBridge` create `awdl0`.

BCMC has the Bridge for the chip manager (`AppleBCMWLANChipManagerPCIeBridge`) and for every AWDL-adjacent interface (`Skywalk`, `Proximity`, `Infra`). **The machinery is present.** AWDL is "off" only because:
1. supported chips are 43602/4350 driven by **open brcmfmac firmware, which lacks Apple's AWDL offload**, and/or
2. the configurator sets `setAWDLSupported(false)` for these chips since the firmware can't honor it.

## 5. Verdict — where the real wall is

- **Kext side: ~95% solved by FireWolf.** Identity injection, virtual SROM, fake OTP, firmware download, Skywalk/Proximity/Infra bridges, and the literal `setAWDLSupported` switch all exist.
- **The only missing piece for AirDrop is AWDL-CAPABLE FIRMWARE for a supported chip.** AWDL is a firmware offload; the open brcmfmac blob doesn't have it; Apple's firmware is chip-specific.

### The breakthrough this analysis surfaces
**BCM43602 is simultaneously (a) supported by BCMC's framework AND (b) a genuine Apple chip** (Mac Pro 2013 / iMac15,1). Therefore **Apple's own AWDL-capable 43602 firmware exists** and is a drop-in for `bcmc-firmware-path`.

=> Highest-value, lowest-cost experiment in this whole investigation:
**Feed BCMC Apple's extracted BCM43602 firmware (instead of the brcmfmac blob) + force `setAWDLSupported(true)` via a one-route Lilu patch, on a 43602 card BCMC already supports.** No new chip, no transplant, no T2. If the Apple 43602 firmware boots under BCMC's configurator, `awdl0` should come up with a real AWDL offload behind it.

---

## 6. Concrete next experiments (in priority order)

**EXP-1 (cheap, definitive): AWDL gate flip on existing setup.**
- Hardware: any BCM43602 card BCMC already supports.
- Build a 1-route Lilu micro-plugin (or fork BCMC's `AppleBCMWLANChipManagerPCIeBridge`) that forces `setAWDLSupported(true)` + `setRangingSupport(true)`.
- Keep brcmfmac firmware first → observe whether `awdl0` appears and whether firmware rejects AWDL iovars. Cheap signal on whether the gate alone does anything.

**EXP-2 (the real shot): Apple firmware swap.**
- Extract Apple's BCM43602 firmware + nvram from a Monterey/Big Sur `AirPortBrcmNIC.kext` (or an IPSW) — the build that drove 43602 with AirDrop natively.
- Point `bcmc-firmware-path`/`bcmc-firmware-hash` at it; synthesize `bcmc-chip-otp`/`bcmc-user-otp` to match a real 43602 module's provisioning.
- Force `setAWDLSupported(true)`. Watch for firmware boot (`setupFirmware ... version=...`) then `awdl0` + a successful AirDrop.

**EXP-3 (debug the WPA crash if STA breaks): `configureManagementFrameProtection(uint)`**
- Apple symbol `AppleBCMWLANCore::configureManagementFrameProtection(j)` is the BCMC-bridged analogue of the thread's `configureSecurityParams` crash. Use KDK + 2-machine LLDB to read the bad arg and route it to a safe value instead of disabling.

**Tooling still required (not doable from a shell):** a 43602 card, a test Mac, the matching KDK, a 2nd machine for KDP. Everything above is the exact symbol/property map to execute against.
