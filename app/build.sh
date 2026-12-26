#!/bin/bash
# Builds app/build.noindex/Macro Pad.app (Spotlight skips .noindex folders, so it only finds the installed copy).
# "app/build.sh install" also puts it in /Applications and reopens it from there.
set -e
cd "$(dirname "$0")"
A="build.noindex/Macro Pad.app/Contents"
mkdir -p "$A/MacOS" "$A/Resources"
swiftc -O -swift-version 5 -parse-as-library -target arm64-apple-macos15.0 Sources/*.swift -o "$A/MacOS/MacroPad"
cp ../device/config.json "$A/Resources/config.json"
# Layered icon, so macOS can tint it to match the user's icon style.
mkdir -p build.noindex/icon
xcrun actool MacroPad.icon --compile build.noindex/icon --app-icon MacroPad --output-partial-info-plist build.noindex/icon/p.plist \
  --platform macosx --minimum-deployment-target 15.0 --errors > build.noindex/icon/log.txt || { grep -A1 "message<" build.noindex/icon/log.txt; echo "BUILD FAILED: the icon"; exit 1; }
cp build.noindex/icon/Assets.car build.noindex/icon/MacroPad.icns "$A/Resources/"
cat > "$A/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Macro Pad</string>
<key>CFBundleIdentifier</key><string>local.macropad.editor</string>
<key>CFBundleExecutable</key><string>MacroPad</string>
<key>CFBundleIconFile</key><string>MacroPad</string>
<key>CFBundleIconName</key><string>MacroPad</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>NSRemovableVolumesUsageDescription</key><string>Macro Pad saves your key settings onto the pad's CIRCUITPY drive.</string>
</dict></plist>
P
codesign --force --sign - "build.noindex/Macro Pad.app"
codesign -v "build.noindex/Macro Pad.app"
echo built
if [ "$1" = install ]; then
  osascript -e 'tell application id "local.macropad.editor" to quit' >/dev/null 2>&1 || true
  for i in $(seq 40); do pgrep -f "MacOS/MacroPad" >/dev/null || break; sleep 0.25; done
  ditto "build.noindex/Macro Pad.app" "/Applications/Macro Pad.app"
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "/Applications/Macro Pad.app"
  open "/Applications/Macro Pad.app"
  echo installed
fi
