# AppleBCMWLANCompanion + rootless AWDL — reverse-engineering plan

This lab extends [0xFireWolf/AppleBCMWLANCompanion](https://github.com/0xFireWolf/AppleBCMWLANCompanion) (BCMC), not fork it. BCMC is a **closed Lilu plugin** that injects Apple’s native `AppleBCMWLANCoreMac` / bus personalities and patches `IO80211FamilyV2` so legacy FullMAC chips work **without OCLP root patches**. It deliberately ships **open brcmfmac firmware** and documents **no AWDL**.

Our work: keep BCMC + SIP on, add AWDL/Continuity by (1) **Apple firmware** where it exists, (2) **forcing the driver’s AWDL capability gate**, (3) **4388-only security bypass** where Hashstore blocks non-Apple silicon.

---

## What BCMC already reverse-engineered (do not redo)

Static RE of BCMC v1.1.0 is in `analysis/FINDINGS.md` and `corpus/bcmc-decompile/`. Confirmed:

| Layer | Mechanism |
|-------|-----------|
| Binding | Lilu personalities spoof `AppleBCMWLANBusInterfacePCIe` / `AppleOLYHAL` for `14e4:43ba` / `43a3` |
| Virtual T2/SROM | `AppleBCMWLANChipConfigurator` + `bcmc-chip-otp`, `bcmc-user-otp`, `bcmc-firmware-path` |
| AWDL switch | `AppleBCMWLANChipManagerPCIe::setAWDLSupported(bool)` — **software gate** |
| Skywalk path | Bridges for Skywalk / Proximity / Infra — **kernel side present** |

**Wall:** open brcmfmac blobs have **no AWDL offload**. Userspace cannot “tie into” firmware; the chip only speaks Apple’s driver dialect. See prior chat: firmware runs **on the NIC**, not in userspace.

---

## What still needs RE (ordered)

### Tier 0 — Solved in this repo (software)

- **P0:** `BCMCompanionAWDL.kext` — routes `setAWDLSupported` / `setRangingSupport` to `true`; Track B adds Core verification bypass. Built: `build/Release/BCMCompanionAWDL.kext`.
- **P2:** OpenCore fragments in `opencore/bcmc/`, `opencore/bcm4388/`, `opencore/continuity/`.

### Tier 1 — Firmware corpus (blocking Track A AirDrop)

| Chip | Source | Tooling here |
|------|--------|----------------|
| BCM43602 | Runtime `.trx` from Monterey Mac with 43602, or IPSW `AirPortBrcmNIC.kext` → **not** ZSIB carve | `scripts/extract-apple-firmware-43602.sh`, `scripts/unwrap-zsib-firmware.py` |
| BCM4388 | `/usr/share/firmware/wifi` on Apple Silicon, or IPSW | `scripts/bundle-firmware-from-system.sh`, `scripts/install-firmware-4388.sh` |

Gate: header must be **raw rambin or HDR0 .trx**, not `ZSIB` (`artifacts/firmware/FIRMWARE-STATUS.md`).

### Tier 2 — Dynamic validation (needs hackintosh hardware)

Use `scripts/run-gate.sh` sequence in `docs/PHASE-GATES.md`:

1. `G-T1-*` — 43602 + Apple `.trx` + `-bcawdl43602` → `awdl0`, `WiFiCapability awdl:1`, AirDrop.
2. `G-T2-*` — 4388 + companion bypass → same (high risk: coprocessor firmware load).

### Tier 3 — Only if Tier 1–2 fail on 4388/4350

Full RE of Sonoma+ stack (not “extract blob”):

1. **KDK** for target build → symbolize `IO80211FamilyV2`, `IOSkywalkFamily`, `AppleBCMWLANCoreMac`.
2. Diff Monterey `IO80211Family` vs Tahoe `IO80211FamilyV2` for AWDL / p2p / Skywalk nexus moves.
3. Breakpoint / log predicates: `wifid`, `wifip2pd`, `sharingd`, `rapportd` during AirDrop.
4. Patch targets: capability iovar rejection, chip-ID tables, `configureManagementFrameProtection` (WPA crash analogue).

This is months-scale; **avoid** if you have genuine **43602/4360** → use **OCLP legacy path** (`opencore/oclp-airdrop/`) instead.

---

## Parallel track: Handoff without AWDL

`opencore/continuity/` — Bluetooth + SMBIOS + rapportd. Handoff does **not** need Wi-Fi RE. AirDrop does.

---

## Decision matrix (from community evidence, not assumptions)

| Hardware | Rootless (BCMC + this lab) | OCLP legacy stack |
|----------|---------------------------|-------------------|
| BCM943602 / 43602 Apple module | **Track A** — Apple `.trx` + AWDL gate | Works today on Tahoe (SIP off) |
| DW1820A / 4350 | Wi-Fi only; AWDL unlikely | Weak |
| BCM4388 in PCIe slot | **Track B** experimental | N/A on PC |
| Fenvi 4360 SoftMAC | Neither track | OCLP only |

---

## Deliverables in BCMC-Lab

```
build/Release/BCMCompanionAWDL.kext     # Lilu plugin (built, x86_64)
artifacts/firmware/bundle-*/            # Runtime firmware manifest (lab Mac 4388)
scripts/*.sh                            # Gates, extract, install, validate
analysis/FINDINGS.md                    # BCMC static RE
docs/PHASE-GATES.md                     # Hardware test checklist
```

Hardware gates (`G-T1-FINAL`, AirDrop send/receive) **cannot** be executed on an M-series lab Mac without a hackintosh test machine — documented, not skipped silently.
