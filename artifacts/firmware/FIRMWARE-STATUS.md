# Apple Wi-Fi firmware for BCMC AWDL — status & extraction plan

## Format question: SETTLED (favorable)
- BCMC's shipped firmware (`brcmfmac43602-pcie_7.35.177.61.bin`) = **raw rambin**, no TRX header, starts `80 f1 40 b8`, 635449 bytes. Its `ChipConfigurator.requestFirmware()` loads a raw `.bin`.
- t2linux/Asahi load Apple's Wi-Fi firmware as a raw `brcmfmac<chip>-pcie.bin` too.
- => Same format family. Apple's RAW (runtime) firmware can feed `bcmc-firmware-path`.

## What each source gives you
| Piece | Source | Status |
|---|---|---|
| CLM (`.clm_blob`) | AdityaGarg8/Apple-Firmware | ✅ downloadable (all chips: 4355/4364/4377/4378/4387/4388) |
| NVRAM (`.txt`) | AdityaGarg8 + PlatformConfig plists already in `/usr/share/firmware/wifi` on this Mac | ✅ available (codenames lanai/formosa/hawaii… = BCMC `bcmc-module-instance`) |
| Bluetooth fw | AdityaGarg8 | ✅ downloadable |
| **Wi-Fi firmware image** | license-restricted — NOT redistributed | ❌ must self-extract |

## The Wi-Fi image — the one piece to self-extract
Two forms of the same firmware exist:
- **Kext-embedded** (in `AirPortBrcmNIC` you have on disk): wrapped in Apple's **`ZSIB` container** (carved 43602 = 615394 B, starts `ZSIB`, awdl/version not plaintext). NOT directly loadable by brcmfmac/BCMC. Carves saved in `carve/` for reference only.
- **Runtime-staged** (what macOS unwraps to feed the chip): the **raw `.trx`** in `/usr/share/firmware/wifi/...`, discoverable via `ioreg -l | grep RequestedFiles`. THIS is the brcmfmac/BCMC-ready form.

### Clean extraction by chip
- **43602 (Track A):** boot a Mac/VM running the 43602 driver (Monterey-era) → `ioreg -l | grep RequestedFiles` → copy the `.trx`+`.clmb`+`.txt` it names from `/usr/share/firmware/wifi/`. (This M-series Mac is 4388, so it does NOT stage 43602.)
- **4388 (Track B):** Apple Silicon stages only PlatformConfig plists on disk (confirmed on this Mac). Extract the 4388 `.trx` from an **Apple Silicon IPSW** via Asahi `python -m firmware.wifi`, or from the cryptex.

## Injection pipeline (no new code — BCMC is the injector + kernel-attacher)
```
Apple raw .trx  +  .clm_blob  +  nvram.txt   (runtime-extracted)
   → DeviceProperties: bcmc-firmware-path / bcmc-firmware-hash (+ regulatory)
   → BCMC ChipConfigurator.downloadFirmware()  → chip RAM
   → AppleBCMWLANCore (native, bound via BCMC's injected personality)
   → setAWDLSupported(true)  (AWDLEnabler 1-route Lilu patch)
   → awdl0 → AirDrop
```

## Lab capture (this Mac, 15.6.1 / 4388)
Runtime bundle: `artifacts/firmware/bundle-15-6-1/` (jura.trx + clmb + nvram + manifest).
`artifacts/firmware/system-firmware.hash.b64` = SHA-256 of jura.trx for `bcmc-firmware-hash` on Track B experiments.

## Open item
Whether BCMC's hash check (`bcmc-firmware-hash`) + `ChipConfigurator` accept Apple's raw `.trx` byte-for-byte vs the brcmfmac `.bin` it expects. Same format family; needs the real `.trx` to test. The `ZSIB` kext-embedded form is the wrong one — do not feed it to BCMC.
