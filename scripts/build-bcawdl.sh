#!/bin/bash
# Build BCMCompanionAWDL.kext (Track B, x86_64 Release)
set -euo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$REPO/artifacts/build" "$REPO/build/Release"
ln -sf ../MacKernelSDK "$REPO/kext/BCMCompanionAWDL/MacKernelSDK" 2>/dev/null || true
mkdir -p "$REPO/kext/BCMCompanionAWDL/Lilu.kext/Contents/Resources"
ln -sf ../../../../Lilu/Lilu/Headers "$REPO/kext/BCMCompanionAWDL/Lilu.kext/Contents/Resources/Headers" 2>/dev/null || true
ln -sf ../../../../Lilu/Lilu/Library "$REPO/kext/BCMCompanionAWDL/Lilu.kext/Contents/Resources/Library" 2>/dev/null || true
xcodebuild -project "$REPO/kext/BCMCompanionAWDL/BCMCompanionAWDL.xcodeproj" \
  -scheme BCMCompanionAWDL -configuration Release \
  ARCHS=x86_64 ONLY_ACTIVE_ARCH=YES SYMROOT="$REPO/build" \
  2>&1 | tee "$REPO/artifacts/build/bcmcompanionawdl-x86_64-release.log"
file "$REPO/build/Release/BCMCompanionAWDL.kext/Contents/MacOS/BCMCompanionAWDL"

# Fallback (if xcodebuild stalls): scripts/build-bcawdl-manual.sh compiles+links with clang.
