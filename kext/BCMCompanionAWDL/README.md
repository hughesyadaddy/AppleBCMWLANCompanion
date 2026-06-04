# BCMCompanionAWDL

Lilu plugin extending [AppleBCMWLANCompanion](https://github.com/0xFireWolf/AppleBCMWLANCompanion) for rootless AWDL experiments.

## Tracks

| Mode | boot-arg | Hooks |
|------|----------|-------|
| **Track A** (BCM43602) | `-bcawdl43602` | `setAWDLSupported` / `setRangingSupport` only |
| **Track B** (BCM4388) | (default) | AWDL gates + `populateRequestedFiles` / `generateVerifyImages` / `configureSecurityParams` bypass |

## Boot-args

| Arg | Effect |
|-----|--------|
| `-bcawdloff` | Disable plugin |
| `-bcawdldbg` | Log AWDL setter calls |
| `-bcawdl43602` | Track A: no Hashstore bypass |
| `-bcawdlsec` | Passthrough `configureSecurityParams` (WPA debug) |

## Build

```bash
bash scripts/build-bcawdl.sh
# → build/Release/BCMCompanionAWDL.kext
```

Bundle ID: `science.bcmclab.bcawdl`

## Requirements

- Stock **BCMC** must load first (Lilu → BCMC → BCMCompanionAWDL).
- Track A still needs **Apple runtime `.trx` firmware** (not kext ZSIB); see `scripts/extract-apple-firmware-43602.sh`.
- AWDL offload only works if the firmware image supports it (Apple 43602 `.trx`, not open brcmfmac).
