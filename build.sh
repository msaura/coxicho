#!/bin/bash
# Builds Coxicho.app (release) next to this script.
set -euo pipefail
cd "$(dirname "$0")"

# `./build.sh --install` puts the app in /Applications and keeps the build cache outside the project folder.
# Recommended when the project lives in a cloud-synced folder: those can turn the app and the cache into
# online-only placeholders, and macOS then refuses to open the app.
SCRATCH="${BUILD_DIR:-.build}"
if [ "${1:-}" = "--install" ]; then
  OUT_APP="${OUT_APP:-/Applications/Coxicho.app}"
  SCRATCH="${BUILD_DIR:-$HOME/Library/Caches/Coxicho-build}"
fi

swift build -c release --scratch-path "$SCRATCH"
BIN="$(swift build -c release --scratch-path "$SCRATCH" --show-bin-path)"

# Optional overrides, used to build a throwaway test copy that does not disturb the installed app:
#   OUT_APP=/some/dir/CoxichoTest.app BUNDLE_ID=com.marcossaura.coxicho.test ./build.sh
APP="${OUT_APP:-Coxicho.app}"
BUNDLE_ID="${BUNDLE_ID:-com.marcossaura.coxicho}"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/Coxicho" "$APP/Contents/MacOS/Coxicho"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
# SwiftPM resource bundles (WhisperKit etc.), if any
for b in "$BIN"/*.bundle; do [ -e "$b" ] && cp -R "$b" "$APP/Contents/Resources/"; done

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>Coxicho</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleIdentifier</key><string>${BUNDLE_ID}</string>
  <key>CFBundleName</key><string>Coxicho</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSMicrophoneUsageDescription</key><string>O Coxicho usa o microfone para transcrever o que você fala.</string>
</dict></plist>
PLIST

# A stable signing identity keeps the macOS permissions (microphone, accessibility, input monitoring)
# across rebuilds. Create it once with tools/make-signing-cert.sh; without it the app is ad-hoc signed
# and macOS asks for the permissions again after every rebuild.
IDENTITY="${SIGN_IDENTITY:-}"
if [ -z "$IDENTITY" ]; then
  if security find-certificate -c "Coxicho Local Signing" >/dev/null 2>&1; then IDENTITY="Coxicho Local Signing"; else IDENTITY="-"; fi
fi
codesign --force --deep --sign "$IDENTITY" "$APP"
echo "Assinado com: $([ "$IDENTITY" = "-" ] && echo "ad-hoc (permissões zeram a cada build)" || echo "$IDENTITY")"
echo "Pronto: $APP"
