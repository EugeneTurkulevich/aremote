#!/bin/bash
# Usage: scripts/build.sh [ARemote|Probe]. Builds and signs dist/<name>.app.
# A stable signature keeps macOS privacy grants across rebuilds.
set -euo pipefail
cd "$(dirname "$0")/.."
PRODUCT="${1:-ARemote}"
case "$PRODUCT" in
  ARemote) NAME=ARemote; ID=local.aremote.app; AGENT=true ;;
  Probe) NAME=ARemoteProbe; ID=local.aremote.probe; AGENT=false ;;
  *) echo "unknown product: $PRODUCT" >&2; exit 1 ;;
esac
swift build -c release --product "$PRODUCT"
APP="dist/$NAME.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$(swift build -c release --show-bin-path)/$PRODUCT" "$APP/Contents/MacOS/$NAME"
if [ "$PRODUCT" = ARemote ]; then
  plutil -lint -s Resources/*.lproj/*.strings
  ditto Resources "$APP/Contents/Resources"
fi
cat > "$APP/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>$ID</string>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleName</key><string>$NAME</string>
<key>CFBundleExecutable</key><string>$NAME</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1</string>
<key>LSMinimumSystemVersion</key><string>27.0</string>
<key>LSUIElement</key><$AGENT/>
<key>NSAppleEventsUsageDescription</key><string>Lets the remote control the active player.</string>
<key>NSBluetoothAlwaysUsageDescription</key><string>Reconnects the remote when you choose that in the menu.</string>
</dict></plist>
P
codesign --force --options runtime --entitlements scripts/ARemote.entitlements --sign "${SIGN_IDENTITY:-Apple Development}" "$APP"
codesign --verify --strict "$APP" && echo "OK: $APP"
