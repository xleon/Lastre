#!/usr/bin/env bash
# Builds Lastre in release mode and packages build/Lastre.app (ad hoc signed).
set -euo pipefail

cd "$(dirname "$0")/.."

VERSION="${VERSION:-0.1.0}"
APP="build/Lastre.app"

swift build -c release
BIN="$(swift build -c release --show-bin-path)"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cp "$BIN/Lastre" "$APP/Contents/MacOS/Lastre"
iconutil -c icns Assets/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"
# SwiftPM resources are looked up through Bundle.module, which fatalErrors if this bundle is missing.
cp -R "$BIN/Lastre_Lastre.bundle" "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key><string>Lastre</string>
    <key>CFBundleIdentifier</key><string>net.xleon.Lastre</string>
    <key>CFBundleName</key><string>Lastre</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>${VERSION}</string>
    <key>CFBundleVersion</key><string>${VERSION}</string>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleLocalizations</key>
    <array>
        <string>en</string>
        <string>es</string>
        <string>de</string>
        <string>fr</string>
        <string>ja</string>
        <string>pt-BR</string>
        <string>ru</string>
        <string>zh-Hans</string>
    </array>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>LSUIElement</key><true/>
    <key>NSLocationUsageDescription</key><string>Lastre uses Location Services only to show the Wi-Fi network name. It never reads or stores your location.</string>
    <key>NSLocationWhenInUseUsageDescription</key><string>Lastre uses Location Services only to show the Wi-Fi network name. It never reads or stores your location.</string>
</dict>
</plist>
PLIST

# Localized Info.plist strings (the location prompt) go in the main bundle, before signing.
xcrun xcstringstool compile Support/InfoPlist.xcstrings --output-directory "$APP/Contents/Resources"

codesign --force --deep -s - "$APP"
codesign --verify --strict "$APP"

echo "Built $APP"
