#!/usr/bin/env bash
# Builds the framework that CocoaPods embeds into the macOS app.
#
# macOS apps built by Flutter are universal (arm64 + x86_64), so the default
# framework contains both slices. Set FLY_SDK_WB_ARCH=arm64 or x64 to package a
# single slice when the app itself is built for one architecture.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
out_root="$root/macos/Frameworks"
framework="$out_root/fnwb.framework"

os="${FLY_SDK_WB_OS:-darwin}"
case "$os" in
  darwin|macos) ;;
  *)
    echo "FLY_SDK_WB_OS=$os cannot be bundled into a macOS app" >&2
    exit 1
    ;;
esac

arch="${FLY_SDK_WB_ARCH:-}"
case "$arch" in
  ""|arm64|aarch64|x64|amd64|x86_64) ;;
  *)
    echo "unsupported FLY_SDK_WB_ARCH: $arch" >&2
    exit 1
    ;;
esac

arm_lib="$root/whitebox/darwin-arm64/libfly_narwhal_wb.dylib"
x64_lib="$root/whitebox/darwin-x64/libfly_narwhal_wb.dylib"
for lib in "$arm_lib" "$x64_lib"; do
  if [ ! -f "$lib" ]; then
    echo "missing white-box library: $lib" >&2
    exit 1
  fi
done

mkdir -p "$framework/Versions/A/Resources"

case "$arch" in
  arm64|aarch64)
    cp -f "$arm_lib" "$framework/Versions/A/fnwb"
    ;;
  x64|amd64|x86_64)
    cp -f "$x64_lib" "$framework/Versions/A/fnwb"
    ;;
  *)
    tmp="$framework/Versions/A/fnwb.tmp.$$"
    lipo -create "$arm_lib" "$x64_lib" -output "$tmp"
    mv -f "$tmp" "$framework/Versions/A/fnwb"
    ;;
esac

install_name_tool -id \
  "@rpath/fnwb" \
  "$framework/Versions/A/fnwb" 2>/dev/null
codesign --force --sign - "$framework/Versions/A/fnwb" >/dev/null 2>&1 || true

cat > "$framework/Versions/A/Resources/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleExecutable</key>
  <string>fnwb</string>
  <key>CFBundleIdentifier</key>
  <string>com.flynarwhal.whitebox</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>fnwb</string>
  <key>CFBundlePackageType</key>
  <string>FMWK</string>
  <key>CFBundleShortVersionString</key>
  <string>1.0</string>
  <key>CFBundleSupportedPlatforms</key>
  <array>
    <string>MacOSX</string>
  </array>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>MinimumOSVersion</key>
  <string>10.14</string>
</dict>
</plist>
PLIST

ln -sfn A "$framework/Versions/Current"
ln -sfn Versions/Current/fnwb "$framework/fnwb"
ln -sfn Versions/Current/Resources "$framework/Resources"

echo "[flynarwhal_sdk] bundled white-box for darwin (${arch:-arm64+x86_64})"
