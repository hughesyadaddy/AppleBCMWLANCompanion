# Setup walkthrough

Run these steps **on your hackintosh**, not on a real Mac.

## If you want AirDrop on Tahoe (most common goal)

Assumes BCM943602CDP / Fenvi T919 (`14e4:43ba`).

### 1. Remove BCMC if present

- Delete `AppleBCMWLANCompanion.kext` from EFI
- Remove `bcmc-*` device properties from `config.plist`
- Remove `wlan.pcie.detectsabotage=0` from boot-args

### 2. Apply OCLP root patches

Download and run **OCLP-Plus** or **OCLP-lzhoang2801** from a USB:

```
https://github.com/YBronst/OCLP-Plus/releases
```

1. Open OCLP → Create macOS Installer (if needed)
2. Post-Install Root Patch → **Wi-Fi**
3. Post-Install Root Patch → **System Volume** + **AMFI**
4. Reboot

Full details: `opencore/oclp-airdrop/README.md`

### 3. Add Bluetooth kexts for Handoff

See `opencore/continuity/README.md` — load BlueToolFixup + BrcmPatchRAM.

### 4. Validate

Copy `scripts/validate-setup.sh` to the hackintosh and run:

```bash
sudo bash validate-setup.sh
```

Expect: `awdl0` exists, `AirPortBrcmNIC` loaded, AirDrop sees nearby devices.

---

## If you want SIP-on Wi-Fi only (no AirDrop)

Assumes same BCM43602 card but you refuse root patches.

### 1. Revert OCLP Wi-Fi patches

See checklist in `docs/DECISION-GUIDE.md`.

### 2. Install firmware

```bash
sudo bash scripts/install-firmware.sh 43602
```

### 3. Edit config.plist

- Add kexts: `Lilu.kext` → `AppleBCMWLANCompanion.kext` (from `binary/`)
- boot-args: `-v wlan.pcie.detectsabotage=0`
- Device properties: paste `opencore/bcmc/device-properties-43602.plist.snippet`
- Adjust PCI path to your board (Hackintool → PCIe)

Full details: `opencore/bcmc/README.md`

### 4. Validate

```bash
sudo bash validate-setup.sh
```

Expect: Wi-Fi works, **no** `awdl0`.

---

## Copy scripts to hackintosh

From this Mac:

```bash
scp -r scripts/ user@hackintosh:~/BCMC-Lab/
scp -r opencore/ user@hackintosh:~/BCMC-Lab/
scp -r docs/ user@hackintosh:~/BCMC-Lab/
```

Or clone the whole BCMC-Lab folder to a USB drive.

---

## What we found in your BCMC kext (v1.1.0)

The Lilu plugin already hooks `setAWDLSupported` on the chip manager — but open brcmfmac firmware cannot perform AWDL offload. That's the rootless AWDL gap. See `docs/RE-NOTES.md` if you want to pursue that research track later.
