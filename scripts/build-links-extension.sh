#!/usr/bin/env bash
# Builds the Safari web extension that hands Spotify links from Safari to the app, without an Xcode
# project. The behaviour is all content.js; the executable is only the NSExtensionRequestHandling
# entry point Safari needs to host a web extension.
#
#   scripts/build-links-extension.sh <host Info.plist> <out dir>
#
# Writes <out dir>/SpotifyGlassLinks.appex. Needs Xcode (xcrun --sdk iphoneos) for clang: there is no
# Swift here, so the iPhoneOS SDK is enough.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HOST_PLIST="${1:?usage: $0 <host Info.plist> <out dir>}"
OUT="${2:?usage: $0 <host Info.plist> <out dir>}"
NAME=SpotifyGlassLinks
APPEX="$OUT/$NAME.appex"
SRC="$ROOT/extension/Links"

rm -rf "$APPEX"
mkdir -p "$APPEX"

echo "==> building $NAME.appex"
# Foundation's _NSExtensionMain is the entry point of every app extension; the class below it is the
# principal class named in Info.plist.
xcrun --sdk iphoneos clang -target arm64-apple-ios16.0 -fobjc-arc -Os -framework Foundation \
  -Xlinker -e -Xlinker _NSExtensionMain -o "$APPEX/$NAME" "$SRC/SGLinksHandler.m"

cp "$SRC/manifest.json" "$SRC/content.js" "$APPEX/"
cp -R "$SRC/images" "$APPEX/images"

sed -e "s/HOST_BUNDLE_ID/$(plutil -extract CFBundleIdentifier raw -o - "$HOST_PLIST")/" \
    -e "s/HOST_SHORT_VERSION/$(plutil -extract CFBundleShortVersionString raw -o - "$HOST_PLIST")/" \
    -e "s/HOST_VERSION/$(plutil -extract CFBundleVersion raw -o - "$HOST_PLIST")/" \
    "$SRC/Info.plist" > "$APPEX/Info.plist"
plutil -convert binary1 "$APPEX/Info.plist"

# Sign last: the signature seals Info.plist, manifest.json, content.js and the icons. Substituting or
# converting the plist afterwards would leave a stale CodeResources, which is exactly the bug in the
# reference appex (its signed identifier is still HOST_BUNDLE_ID.links).
codesign -f -s - "$APPEX" >/dev/null 2>&1
echo "    $APPEX"
