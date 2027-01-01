#!/bin/bash

set -e
cd "$(dirname "$0")"
APP="../NiecheEmu.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>NiecheEmu</string>
  <key>CFBundleDisplayName</key><string>尼彩 CBE 模拟器</string>
  <key>CFBundleIdentifier</key><string>local.nieche.cbeemu</string>
  <key>CFBundleVersion</key><string>1.0.1</string>
  <key>CFBundleShortVersionString</key><string>1.0.1</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleExecutable</key><string>NiecheEmu</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  <key>CFBundleIconFile</key><string>NiecheEmu</string>
</dict></plist>
PLIST

SDKS="$(xcrun --show-sdk-path 2>/dev/null)"
for d in $(ls -d /Library/Developer/CommandLineTools/SDKs/MacOSX[0-9]*.sdk 2>/dev/null | sort -rV); do
  SDKS="$SDKS $d"
done
BUILT=""
for SDK in $SDKS; do
  [ -d "$SDK" ] || continue
  if swiftc -O -parse-as-library \
       -target arm64-apple-macos13.0 \
       -sdk "$SDK" \
       -framework SwiftUI -framework AppKit -framework AVFoundation \
       -o "$APP/Contents/MacOS/NiecheEmu" \
       NiecheEmu.swift Library.swift MirrorSafety.swift Upscale.swift Keypad.swift Sound.swift Cheat.swift 2>/tmp/nieche-swiftc.log; then
    BUILT="$SDK"
    break
  fi
done
if [ -z "$BUILT" ]; then
  echo "!! 所有可用 SDK 都编不过，最后一次的错误："
  tail -20 /tmp/nieche-swiftc.log
  exit 1
fi
echo "SDK：$(basename "$BUILT")"

cp icons/NiecheEmu.icns LICENSE THIRD-PARTY.md "$APP/Contents/Resources/"

ENGINE=""
for e in "${CARGO_TARGET_DIR:-../emu-core-rs/target}/release/engine" "../emu-core-rs/target/release/engine"; do
  [ -x "$e" ] && ENGINE="$e" && break
done

if [ -z "$ENGINE" ]; then
  echo "!! 没找到 engine，先在 emu-core-rs 里 cargo build --release"
  exit 1
fi
cp "$ENGINE" "$APP/Contents/Resources/engine"
strip -S "$APP/Contents/Resources/engine" 2>/dev/null
echo "已打包引擎 ($ENGINE)"

codesign --force --sign - "$APP/Contents/Resources/engine"
codesign --force --sign - "$APP"
codesign --verify --strict --deep "$APP"
echo "已构建并签名（ad-hoc）$APP"
