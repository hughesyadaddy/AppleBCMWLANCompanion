#!/bin/bash
# build-bcawdl-manual.sh — compile+link BCMCompanionAWDL.kext with clang directly.
# Use when xcodebuild stalls. Produces an ad-hoc-signed x86_64 kext in build/Release.
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
PROJ="$REPO/kext/BCMCompanionAWDL"
SDK="$(xcrun --sdk macosx --show-sdk-path)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# Lilu headers (mirror build-bcawdl.sh symlink layout)
ln -sf ../MacKernelSDK "$PROJ/MacKernelSDK" 2>/dev/null || true
mkdir -p "$PROJ/Lilu.kext/Contents/Resources"
ln -sf ../../../../Lilu/Lilu/Headers "$PROJ/Lilu.kext/Contents/Resources/Headers" 2>/dev/null || true
ln -sf ../../../../Lilu/Lilu/Library "$PROJ/Lilu.kext/Contents/Resources/Library" 2>/dev/null || true

CXXFLAGS=(-arch x86_64 -isysroot "$SDK" -mkernel -std=gnu++17 -fno-builtin
  -fno-exceptions -fno-rtti -fno-common -fapple-kext
  -DKERNEL -DKERNEL_PRIVATE -DAPPLE -DPRODUCT_NAME=BCMCompanionAWDL -DMODULE_VERSION=1.0.0
  -I "$PROJ/MacKernelSDK/Headers" -I "$PROJ/Lilu.kext/Contents/Resources" -I "$PROJ")

echo "=== compile ==="
xcrun clang++ "${CXXFLAGS[@]}" -c "$PROJ/BCMCompanionAWDL/BCMCompanionAWDL.cpp" -o "$WORK/main.o"
xcrun clang++ "${CXXFLAGS[@]}" -c "$REPO/kext/Lilu/Lilu/Library/plugin_start.cpp" -o "$WORK/ps.o"

echo "=== link ==="
xcrun clang++ -arch x86_64 -isysroot "$SDK" -mkernel -nostdlib -Xlinker -kext \
  "$WORK/main.o" "$WORK/ps.o" "$PROJ/MacKernelSDK/Library/x86_64/libkmod.a" \
  -o "$WORK/BCMCompanionAWDL"

KEXT="$REPO/build/Release/BCMCompanionAWDL.kext"
mkdir -p "$KEXT/Contents/MacOS"
cp "$WORK/BCMCompanionAWDL" "$KEXT/Contents/MacOS/BCMCompanionAWDL"

# Materialize a processed Info.plist from the Xcode template (substitute build vars)
# only when the bundle lacks one. Never overwrite a plist already processed by xcodebuild.
if [ ! -f "$KEXT/Contents/Info.plist" ] && [ -f "$PROJ/BCMCompanionAWDL/Info.plist" ]; then
  sed -e 's/\$(EXECUTABLE_NAME)/BCMCompanionAWDL/g' \
      -e 's/\$(PRODUCT_NAME:rfc1034identifier)/BCMCompanionAWDL/g' \
      -e 's/\$(PRODUCT_NAME)/BCMCompanionAWDL/g' \
      -e 's/\$(PRODUCT_BUNDLE_IDENTIFIER)/science.bcmclab.bcawdl/g' \
      -e 's/\$(MARKETING_VERSION)/1.0.0/g' \
      -e 's/\$(CURRENT_PROJECT_VERSION)/1.0.0/g' \
      "$PROJ/BCMCompanionAWDL/Info.plist" > "$KEXT/Contents/Info.plist"
fi

if [ ! -f "$KEXT/Contents/Info.plist" ]; then
  echo "ERROR: $KEXT/Contents/Info.plist missing and no template to generate it" >&2
  exit 1
fi

codesign --force --sign - "$KEXT"

file "$KEXT/Contents/MacOS/BCMCompanionAWDL"
echo "BT transport patch bytes:"
otool -s __TEXT __const "$KEXT/Contents/MacOS/BCMCompanionAWDL" 2>/dev/null | grep -i 'bb 07' || true
