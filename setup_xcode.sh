#!/bin/bash
# Prepares the App Store build: fetches ExifTool and XcodeGen, then generates MetaScrub.xcodeproj.
# Needs full Xcode (free in the Mac App Store), not only the Command Line Tools.
set -euo pipefail
cd "$(dirname "$0")"

DEV_DIR="$(xcode-select -p 2>/dev/null || true)"
if [[ "$DEV_DIR" != *"Xcode"*".app"* ]]; then
  echo "Full Xcode isn't selected (current: ${DEV_DIR:-none})."
  echo "1. Install Xcode from the Mac App Store."
  echo "2. Run:  sudo xcode-select -s /Applications/Xcode.app"
  echo "3. Run this script again."
  exit 1
fi

echo "▸ Getting ExifTool"
if [ ! -d vendor/exiftool ]; then
  mkdir -p vendor
  git clone --depth 1 https://github.com/exiftool/exiftool.git vendor/exiftool
else
  git -C vendor/exiftool pull --ff-only --quiet || echo "  (couldn't update ExifTool, using the copy already here)"
fi
rm -rf Vendor/bundle/exiftool
mkdir -p Vendor/bundle/exiftool
cp vendor/exiftool/exiftool Vendor/bundle/exiftool/
cp -R vendor/exiftool/lib Vendor/bundle/exiftool/
echo "  ExifTool $(/usr/bin/perl Vendor/bundle/exiftool/exiftool -ver)"

echo "▸ Getting XcodeGen"
if command -v xcodegen >/dev/null; then
  XCODEGEN="xcodegen"
else
  if [ ! -x tools/xcodegen/bin/xcodegen ]; then
    mkdir -p tools
    curl -fsSL -o tools/xcodegen.zip https://github.com/yonaskolb/XcodeGen/releases/latest/download/xcodegen.zip
    unzip -q -o tools/xcodegen.zip -d tools
    rm tools/xcodegen.zip
  fi
  XCODEGEN="tools/xcodegen/bin/xcodegen"
fi

echo "▸ Generating MetaScrub.xcodeproj"
"$XCODEGEN" generate --spec project.yml

echo
echo "Done. Next:"
echo "  open MetaScrub.xcodeproj"
echo "  Then follow STORE.md: set your Team and bundle ID, then Product → Archive."
