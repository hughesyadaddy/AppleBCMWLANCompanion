# Decision guide

## Step 1 — Identify your card

Run on the hackintosh:

```bash
system_profiler SPPCIDataType | grep -A5 "802.11\|Wi-Fi\|Airport\|14e4"
```

Or:

```bash
ioreg -l -p IOService -w0 | grep -i "vendor-id\|device-id" | head -4
```

| PCI IDs | Card examples | Verdict |
|---------|---------------|---------|
| `14e4:43ba` | BCM943602CDP/CS, Fenvi T919, DW1830 | **AirDrop-capable hardware** |
| `14e4:43a3` | DW1820A, BCM94350ZAE | Wi-Fi only; no AirDrop path today |
| `14e4:4464` | BCM4364 (Mac Pro 2019) | OCLP path; not BCMC |
| `14e4:4488` / `4425` / `4433` | BCM4377/4378/4387 | Not supported on PC (T2 firmware load) |

## Step 2 — Pick your priority

### Priority A: Keep SIP on, accept no AirDrop

→ **BCMC path** (`opencore/bcmc/`)

- Rootless Lilu kext hooks the *new* Apple Wi-Fi stack
- Uses open brcmfmac firmware (no AWDL offload)
- Requires VT-d + AppleVTD (or accept slower Wi-Fi with `bcmc-disable-io-mapper`)
- Must **remove** any existing OCLP Wi-Fi root patches first

### Priority B: AirDrop / AirPlay / AWDL on Tahoe

→ **OCLP legacy path** (`opencore/oclp-airdrop/`)

- Restores `IO80211FamilyLegacy` + `AirPortBrcmNIC` + legacy `IOSkywalk`
- Apple's firmware inside `AirPortBrcmNIC.kext` provides AWDL
- Requires relaxed SIP, AMFI bypass, root patches
- Use OCLP-Plus / lzhoang2801 fork for Tahoe 26.x

### Priority C: AirDrop without root patches

→ **Not available today** for any Broadcom card on Sonoma+.

BCMC explicitly documents AWDL as unsupported. The kext contains a `setAWDLSupported` hook but open firmware cannot perform AWDL offload. See `docs/RE-NOTES.md`.

### Priority D: Handoff / Universal Clipboard only

→ **Continuity path** (`opencore/continuity/`)

- Mostly Bluetooth + SMBIOS + rapportd
- Works alongside either Wi-Fi path
- Does not require AWDL

## Step 3 — macOS version fallback

If you have BCM43602 and refuse root patches: **stay on Ventura (13.x)** or earlier. The legacy driver still ships; AirDrop works natively.

## Mutual exclusion checklist

Before enabling BCMC, verify these are **absent** from `config.plist`:

- [ ] `AMFIPass.kext`
- [ ] `IO80211FamilyLegacy.kext`
- [ ] `AirPortBrcmNIC.kext`
- [ ] Legacy `IOSkywalkFamily.kext` (downgraded copy)
- [ ] Block entry for vanilla `IOSkywalkFamily.kext`
- [ ] `csr-active-config` is `00000000` (SIP enabled)

Before enabling OCLP Wi-Fi patches, verify these are **absent**:

- [ ] `AppleBCMWLANCompanion.kext`
- [ ] `bcmc-firmware-path` device properties
- [ ] `wlan.pcie.detectsabotage=0` boot-arg (BCMC-specific)
