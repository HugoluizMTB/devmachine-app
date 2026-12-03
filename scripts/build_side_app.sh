#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

NAME="${SIDE_APP_NAME:-Devmachine Next}"
BUNDLE_ID="${SIDE_APP_BUNDLE_ID:-app.devmachine.mac.next}"
DEST="${SIDE_APP_DEST:-$HOME/Applications}"

./scripts/package_app.sh

APP="build/$NAME.app"
rm -rf "$APP"
mv build/DevmachineApp.app "$APP"
PLIST="$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $BUNDLE_ID" "$PLIST"
/usr/libexec/PlistBuddy -c "Set :CFBundleName $NAME" "$PLIST"
/usr/libexec/PlistBuddy -c "Delete :CFBundleDisplayName" "$PLIST" 2>/dev/null || true
/usr/libexec/PlistBuddy -c "Add :CFBundleDisplayName string $NAME" "$PLIST"

codesign --force --sign - "$APP/Contents/Resources/zmx/zmx"
codesign --force --sign - "$APP/Contents/Helpers/mosh-client"
codesign --force --sign - "$APP"
codesign --verify --deep --strict "$APP"

mkdir -p "$DEST"
pkill -f "$DEST/$NAME.app/Contents/MacOS/DevmachineApp" 2>/dev/null || true
rm -rf "$DEST/$NAME.app"
cp -R "$APP" "$DEST/"
echo "Installed: $DEST/$NAME.app ($BUNDLE_ID)"
