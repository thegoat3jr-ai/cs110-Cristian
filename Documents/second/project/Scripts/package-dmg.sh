#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

readonly VERSION="0.6.0"
readonly APP="$ROOT/JarvisLocal.app"
readonly DMG="$ROOT/JarvisLocal-${VERSION}.dmg"
readonly STAGING="$ROOT/.build/dmg-staging"

"$ROOT/Scripts/build-app.sh"

rm -rf "$STAGING" "$DMG"
mkdir -p "$STAGING"
cp -R "$APP" "$STAGING/JarvisLocal.app"
ln -s /Applications "$STAGING/Applications"

# The signed app is copied unchanged; verify before packaging.
codesign --verify --deep --strict "$STAGING/JarvisLocal.app"
codesign --display --verbose=4 "$STAGING/JarvisLocal.app" 2>&1 | grep -E 'Identifier=|TeamIdentifier=|Runtime Version=' || true

hdiutil create \
  -volname "Jarvis Local $VERSION" \
  -srcfolder "$STAGING" \
  -ov \
  -format UDZO \
  "$DMG"

hdiutil verify "$DMG"
printf '\nCreated: %s\n' "$DMG"
printf 'Version: %s\n' "$VERSION"
printf '\nOptional notarization commands:\n'
printf '  xcrun notarytool submit "%s" --keychain-profile YOUR_PROFILE --wait\n' "$DMG"
printf '  xcrun stapler staple "%s"\n' "$APP"
printf '  xcrun stapler validate "%s"\n' "$APP"
