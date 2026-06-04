# Unified Build Plan — Rootless AWDL for BCM43602 + BCM4388

Goal: native AWDL/AirDrop on **both** BCM43602 (Track A) and BCM4388 (Track B),
**rootless** (Apple kexts untouched, OpenCore not forked), via:

```
OpenCore config.plist  (DeviceProperties + boot-args + NVRAM + kext load)
   → Lilu  +  BCMC (stock, closed)        firmware upload, OTP/identity, ChipConfigurator
   → BCMCompanionAWDL (OUR plugin)         verification bypass, AWDL gate, security stub, 4434 probe
   → AppleBCMWLANCore / IO80211FamilyV2 / IOSkywalkFamily  (Apple stock — untouched)
   → awdl0 → AirDrop
```

NOTE: the Fenvi **BCM4360 (0x43a0) is SoftMAC and works with NEITHER track** — it stays on
the OCLP root-patch path already installed on VM 103. This plan is for FullMAC cards only.

Legend: 🟢 software-only (doable now) · 🟡 needs hardware · 🔴 genuine unknown

---

## Phase 0 — One companion kext for both chips  ✅ DONE
`BCMCompanionAWDL.cpp` implements AWDL gates for both tracks; `-bcawdl43602` disables 4388-only
Hashstore bypass. Built artifact: `build/Release/BCMCompanionAWDL.kext` (verify with `strings … | grep AWDL`).

Remaining P0 item: BCMC `pci14e4,4434` personality / DeviceProperties for 4388 bind (OpenCore only).
GATE P0: `bash scripts/build-bcawdl.sh` → Mach-O contains `setAWDLSupported` routes.

---

## Phase 1 — Firmware acquisition (the real bottleneck)
Need raw `.bin(trx)` + `.clm_blob` + nvram `.txt` per chip (brcmfmac/BCMC format).

### Track A — 43602
- 🟢 Option 1: unwrap the **ZSIB** container in the on-disk `AirPortBrcmNIC` →
  `artifacts/firmware/carve/` (attempt; format undocumented). 🔴 success uncertain.
- 🟡 Option 2 (clean): runtime-extract from a **43602 Mac / Monterey** via
  `ioreg -l | grep RequestedFiles` → copy from `/usr/share/firmware/wifi/`.
- CLM/NVRAM: AdityaGarg8 repo + the `*-PlatformConfig.plist` codenames.

### Track B — 4388
- 🟡 Extract from an **Apple Silicon IPSW** via Asahi `python -m firmware.wifi`,
  or from this Mac's cryptex. (Wi-Fi image is the non-redistributable piece.)
- CLM/NVRAM: AdityaGarg8 (`brcmbt4388…`, codename `willamette`).

Deliverable: `apple-43602-awdl.{bin,clm_blob,txt}` + `apple-4388-awdl.{bin,clm_blob,txt}` + sha256.
GATE P1: files present, hashes set, header = raw rambin (NOT `ZSIB`).

---

## Phase 2 — OpenCore config for both  🟢
Per-track DeviceProperties on the card's `PciRoot(...)` path:
```
# Track A (43602)
bcmc-firmware-path = /usr/local/share/Firmware/Wifi/apple-43602-awdl.bin
bcmc-firmware-hash = <sha256>
bcmc-chip-otp / bcmc-user-otp = <synth or real provisioning>
# Track B (4388)
bcmc-fake-chip-number = 0x4434 ; bcmc-module-instance = willamette ; + firmware/otp as above
```
- boot-args: `-bcawdldbg` (+ `-bcawdl43602` on Track A; `-bcawdlsec` only for WPA debugging)
- NVRAM `csr-active-config`: target SIP-on; relax only if unsigned-kext loading requires it
- Kext order: **Lilu → BCMC → BCMCompanionAWDL**
GATE P2: `ocvalidate config.plist` passes.

---

## Phase 3 — Hardware bring-up (per track)  🟡
Run the existing gate harness (`scripts/run-gate.sh`) on the hackintosh, cold-boot between:
1. firmware boots → `setupFirmware … version=…`
2. `ifconfig awdl0` exists, `WiFiCapability:[awdl:1]`
3. STA associates (or AWDL-only if `configureSecurityParams` still fights)
4. **AirDrop bidirectional** = G-FINAL
GATE P3: G-T(A|B)-FINAL pass.

---

## Risk register (honest)
- 🔴 **ZSIB unwrap** (Track A firmware from on-disk kext) — undocumented; may fail → fall back to a real 43602 Mac.
- 🔴 **4388 coprocessor firmware-load** — a 4388 may refuse firmware over PCIe without the Apple-Silicon coprocessor. This is the single biggest unknown; could block Track B entirely.
- 🟡 **Hardware required** — need a 43602 PCIe card (DW1830 / BCM943602CDP) and/or a 4388 module. The Fenvi 4360 works for neither.
- 🟡 **Symbol drift** — mangled symbols must match the target macOS build; re-verify per version.
- 🟢 **Closed BCMC dependency** — Track A/B both require stock BCMC running first; we extend, not replace it.

## Build order summary
P0 (kext, now) → P1 (firmware: A via ZSIB-attempt/real-Mac, B via IPSW) → P2 (OC config, now) →
P3 (per-track hardware gates). P0+P2 are doable today; P1 is the bottleneck; P3 needs the card.
