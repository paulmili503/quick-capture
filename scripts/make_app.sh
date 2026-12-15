#!/usr/bin/env bash
# Builds Quick Capture in release mode and assembles an ad-hoc signed app bundle.
# Idempotent: re-running updates the bundle in place.
# Override the destination with QC_APP_PATH (default: /Applications/Quick Capture.app).
set -euo pipefail

cd "$(dirname "$0")/.."

APP="${QC_APP_PATH:-/Applications/Quick Capture.app}"
EXEC_NAME="Quick Capture"
PRODUCT="QuickCaptureApp"

swift build -c release --product "$PRODUCT"
BIN_DIR="$(swift build -c release --show-bin-path)"

mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp -f "$BIN_DIR/$PRODUCT" "$APP/Contents/MacOS/$EXEC_NAME"
chmod 755 "$APP/Contents/MacOS/$EXEC_NAME"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>Quick Capture</string>
    <key>CFBundleExecutable</key>
    <string>${EXEC_NAME}</string>
    <key>CFBundleIdentifier</key>
    <string>com.paulmili.quick-capture</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Quick Capture</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>0.1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSCalendarsFullAccessUsageDescription</key>
    <string>Quick Capture shows the rest of today's events in its Today panel.</string>
    <key>NSCalendarsUsageDescription</key>
    <string>Quick Capture shows the rest of today's events in its Today panel.</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSRemindersFullAccessUsageDescription</key>
    <string>Quick Capture adds the tasks you capture to your default Reminders list and shows the reminders due today.</string>
    <key>NSRemindersUsageDescription</key>
    <string>Quick Capture adds the tasks you capture to your default Reminders list and shows the reminders due today.</string>
</dict>
</plist>
PLIST

plutil -lint "$APP/Contents/Info.plist"
codesign --force --deep -s - "$APP"
touch "$APP"

echo "Built: $APP"
