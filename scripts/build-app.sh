#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIGURATION="${1:-release}"

cd "$ROOT"
swift build -c "$CONFIGURATION"
BIN_DIR="$(swift build -c "$CONFIGURATION" --show-bin-path)"

RESOURCE_BUNDLE="$BIN_DIR/xiaocai-resume_ResumeCore.bundle"
if [[ ! -d "$RESOURCE_BUNDLE" ]]; then
  echo "找不到 ResumeCore 资源包：$RESOURCE_BUNDLE" >&2
  exit 1
fi

APP="$ROOT/dist/简历架.app"
STAGING="$ROOT/dist/.简历架.app.$$"
LEGACY_APP="$ROOT/dist/Xiaocai Resume.app"
CLI_DIR="$ROOT/dist/bin"
trap 'rm -rf "$STAGING"' EXIT

rm -rf "$STAGING"
mkdir -p "$STAGING/Contents/MacOS" "$STAGING/Contents/Helpers" "$STAGING/Contents/Resources"
cp "$BIN_DIR/ResumeApp" "$STAGING/Contents/MacOS/XiaocaiResume"
cp "$BIN_DIR/resume" "$STAGING/Contents/Helpers/resume"
chmod 755 "$STAGING/Contents/Helpers/resume"
cp -R "$RESOURCE_BUNDLE" "$STAGING/Contents/Resources/"
cp -R "$RESOURCE_BUNDLE/templates" "$STAGING/Contents/Resources/templates"
cp "$ROOT/Support/AppIcon.icns" "$STAGING/Contents/Resources/AppIcon.icns"
cp "$ROOT/Support/Info.plist" "$STAGING/Contents/Info.plist"
codesign --force --deep --sign - "$STAGING" >/dev/null 2>&1 || true

mkdir -p "$ROOT/dist"
rm -rf "$APP"
mv "$STAGING" "$APP"
if [[ -d "$LEGACY_APP" ]]; then
  rm -rf "$LEGACY_APP"
fi
trap - EXIT

mkdir -p "$CLI_DIR"
rm -f "$CLI_DIR/resume"
rm -rf "$CLI_DIR/xiaocai-resume_ResumeCore.bundle" "$CLI_DIR/templates"
cp "$BIN_DIR/resume" "$CLI_DIR/resume"
cp -R "$RESOURCE_BUNDLE" "$CLI_DIR/"
cp -R "$RESOURCE_BUNDLE/templates" "$CLI_DIR/templates"

echo "$CLI_DIR/resume"
echo "$APP"
