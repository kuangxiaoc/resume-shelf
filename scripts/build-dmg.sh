#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIGURATION="${1:-release}"

bash "$ROOT/scripts/build-app.sh" "$CONFIGURATION"

APP="$ROOT/dist/简历架.app"
PLIST="$APP/Contents/Info.plist"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$PLIST")"
DMG="$ROOT/dist/ResumeShelf-${VERSION}.dmg"
STAGING="$ROOT/dist/.dmg-staging.$$"

if [[ ! -d "$APP" ]]; then
  echo "找不到 app：$APP" >&2
  exit 1
fi

trap 'rm -rf "$STAGING"' EXIT
rm -rf "$STAGING"
mkdir -p "$STAGING"

ditto "$APP" "$STAGING/简历架.app"
ln -s /Applications "$STAGING/Applications"

rm -f "$DMG"
hdiutil create \
  -volname "简历架" \
  -srcfolder "$STAGING" \
  -ov \
  -format UDZO \
  "$DMG" >/dev/null
hdiutil verify "$DMG" >/dev/null

echo "$DMG"
