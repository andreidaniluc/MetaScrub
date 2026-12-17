#!/bin/bash
# Builds MetaScrub.app and a zip you can send to people.
# Needs only Apple's Command Line Tools:  xcode-select --install
#
# Optional settings (environment variables):
#   APP_NAME="MetaScrub"              app name
#   BUNDLE_ID="com.example.metascrub" change to your own reverse domain
#   VERSION="1.0"
#   SIGN_ID="Developer ID Application: Your Name (TEAMID)"   sign for public release
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="${APP_NAME:-MetaScrub}"
BUNDLE_ID="${BUNDLE_ID:-com.example.metascrub}"
VERSION="${VERSION:-1.0}"
BUILD_NUMBER="$(date +%Y%m%d%H%M)"
SIGN_ID="${SIGN_ID:--}"

command -v xcrun >/dev/null || { echo "Install Apple's Command Line Tools first:  xcode-select --install"; exit 1; }
[ -x /usr/bin/perl ] || { echo "This Mac has no /usr/bin/perl, which ExifTool needs."; exit 1; }

echo "▸ Getting ExifTool"
if [ ! -d vendor/exiftool ]; then
  mkdir -p vendor
  git clone --depth 1 https://github.com/exiftool/exiftool.git vendor/exiftool
else
  git -C vendor/exiftool pull --ff-only --quiet || echo "  (couldn't update ExifTool, using the copy already here)"
fi
echo "  ExifTool $(/usr/bin/perl vendor/exiftool/exiftool -ver)"

echo "▸ Compiling"
rm -rf build && mkdir -p build
SDK="$(xcrun --sdk macosx --show-sdk-path)"
for ARCH in arm64 x86_64; do
  xcrun swiftc -O -parse-as-library -sdk "$SDK" -target "$ARCH-apple-macos13.0" \
    Sources/*.swift -o "build/$APP_NAME-$ARCH"
done
lipo -create "build/$APP_NAME-arm64" "build/$APP_NAME-x86_64" -output "build/$APP_NAME"

echo "▸ Assembling $APP_NAME.app"
APP="build/$APP_NAME.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/exiftool"
cp "build/$APP_NAME" "$APP/Contents/MacOS/$APP_NAME"
cp Resources/categories.json Resources/scrub_exiftool_config.pl Resources/AppLogo.png "$APP/Contents/Resources/"
cp vendor/exiftool/exiftool "$APP/Contents/Resources/exiftool/"
cp -R vendor/exiftool/lib "$APP/Contents/Resources/exiftool/"
iconutil -c icns Resources/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"
sed -e "s/__APP_NAME__/$APP_NAME/g" -e "s/__BUNDLE_ID__/$BUNDLE_ID/g" \
    -e "s/__VERSION__/$VERSION/g" -e "s/__BUILD__/$BUILD_NUMBER/g" \
    Resources/Info.plist > "$APP/Contents/Info.plist"

echo "▸ Signing"
if [ "$SIGN_ID" = "-" ]; then
  codesign --force --deep --sign - "$APP"
  echo "  Ad-hoc signed. Other Macs will ask people to confirm before the first launch."
else
  codesign --force --deep --options runtime --timestamp --sign "$SIGN_ID" "$APP"
  echo "  Signed with $SIGN_ID. Notarize the zip before sharing it publicly (see README)."
fi

echo "▸ Zipping"
ditto -c -k --keepParent "$APP" "build/$APP_NAME.zip"

echo
echo "Done:"
echo "  build/$APP_NAME.app   (drag it into Applications)"
echo "  build/$APP_NAME.zip   (send this to people)"
