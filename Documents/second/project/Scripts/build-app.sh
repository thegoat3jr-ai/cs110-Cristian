#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

# Stable values are intentional: macOS TCC keys Screen Recording and
# Accessibility permissions to the signed bundle identity.
readonly BUNDLE_IDENTIFIER="local.jarvis.assistant"
readonly SIGNING_IDENTITY="743A92BA866FA11D05038C636624C3B70F4A192B"

swift build -c release

APP="$ROOT/JarvisLocal.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/JarvisLocal "$APP/Contents/MacOS/JarvisLocal"

# Generate a stable, recognizable local app icon without requiring an asset package.
ICONSET="$ROOT/.build/JarvisLocal.iconset"
rm -rf "$ICONSET" "$APP/Contents/Resources/JarvisLocal.icns"
mkdir -p "$ICONSET"
swiftc -O -framework AppKit "$ROOT/Scripts/make-icon.swift" -o "$ROOT/.build/make-jarvis-icon"
"$ROOT/.build/make-jarvis-icon" "$ICONSET"
iconutil --convert icns --output "$APP/Contents/Resources/JarvisLocal.icns" "$ICONSET"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDisplayName</key><string>Jarvis Local</string>
    <key>CFBundleExecutable</key><string>JarvisLocal</string>
    <key>CFBundleIconFile</key><string>JarvisLocal</string>
    <key>CFBundleIdentifier</key><string>$BUNDLE_IDENTIFIER</string>
    <key>CFBundleName</key><string>Jarvis Local</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.6.0</string>
    <key>CFBundleVersion</key><string>6</string>
    <key>LSMultipleInstancesProhibited</key><true/>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>NSMicrophoneUsageDescription</key><string>Jarvis listens only when you enable voice mode or hold your Dictation Mode hotkey. Dictation audio is transcribed on this Mac and never uploaded or stored.</string>
    <key>NSSpeechRecognitionUsageDescription</key><string>Jarvis converts your voice commands and dictation to text using on-device speech recognition. Dictation audio never leaves this Mac.</string>
    <key>NSRemindersUsageDescription</key><string>Jarvis creates and manages reminders only after you review and confirm each change.</string>
    <key>NSAppleEventsUsageDescription</key><string>Jarvis uses approved accessibility actions to control apps on your Mac.</string>
</dict>
</plist>
PLIST

# Sign with the pinned Apple Development identity. Never fall back to ad-hoc
# signing: TCC permissions must continue to identify the same signed bundle.
codesign --force --options runtime --sign "$SIGNING_IDENTITY" "$APP" >/dev/null

echo "Built $APP"
echo "Open it with: open $APP"
