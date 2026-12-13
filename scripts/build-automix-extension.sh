#!/usr/bin/env bash
# Builds the two AutoMix satellite dylibs without an Xcode project. They are pure Swift function
# libraries: the core tweak dlopens one of them, checks SGAutoMixPlannerMissing, and calls
# SGAutoMixPlan to turn two per-song analysis JSONs into SonicKit's Transition JSON.
#
#   scripts/build-automix-extension.sh <out dir>
#
# Writes <out dir>/Frameworks/SpotifyGlassAutoMix.dylib (iOS 27 layout, weak-links
# _SonicKit_MusicKit) and <out dir>/Frameworks/SpotifyGlassAutoMix26.dylib (iOS 26 layout,
# weak-links _SonicKit_MusicKit_Packages directly). Needs Xcode's iPhoneOS SDK and swiftc.
#
# The private Swift module is not in the SDK, so Interface27.swift is first compiled to a
# .swiftmodule under the module's own name. The satellites compile against that declaration, and
# each one is linked against a generated .tbd that names exactly the SonicKit symbols its object
# references, so the framework is a weak load at runtime and nothing is resolved at build time.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${1:?usage: $0 <out dir>}"
SRC="$ROOT/extension/AutoMix"
MODULE=_SonicKit_MusicKit_Packages
TARGET=arm64-apple-ios26.0
SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
SWIFTC="$(xcrun --sdk iphoneos --find swiftc)"

WORK="$OUT/.automix"
rm -rf "$OUT/Frameworks" "$WORK"
mkdir -p "$OUT/Frameworks" "$WORK/frameworks"

echo "==> compiling $MODULE.swiftmodule"
"$SWIFTC" -emit-module -parse-as-library -module-name "$MODULE" -target "$TARGET" -sdk "$SDK" -O \
  -emit-module-path "$WORK/$MODULE.swiftmodule" "$SRC/Interface27.swift"

# One variant: <suffix> <weak framework> <dylib name> <extra flags...>
build() {
  local suffix="$1" framework="$2" dylib="$3"; shift 3
  local probe="$WORK/$suffix.probe.o"
  local object="$WORK/$suffix.o"
  local syms="$WORK/$suffix.syms"
  local fwdir="$WORK/frameworks/$framework.framework"
  local symbols="$WORK/SGAutoMixWeakSymbols-$suffix.swift"

  echo "==> $dylib (weak-links $framework)"
  # The empty list first: the object's undefined SonicKit symbols are what the real list contains.
  printf 'let SGAMXWeakSymbols: [String] = []\n' > "$WORK/SGAutoMixWeakSymbols-empty.swift"
  "$SWIFTC" -emit-object -wmo -parse-as-library -module-name SpotifyGlassAutoMix \
    -target "$TARGET" -sdk "$SDK" -O -I "$WORK" "$@" \
    -o "$probe" "$SRC/SGAutoMixLayout.swift" "$SRC/SGAutoMixPlan.swift" \
    "$WORK/SGAutoMixWeakSymbols-empty.swift"

  nm -u "$probe" | awk '{print $NF}' | grep '^_\$s015_SonicKit_Music' | sort -u > "$syms"

  {
    echo "let SGAMXWeakSymbols: [String] = ["
    sed 's/^/    "/; s/$/",/' "$syms"
    echo "]"
  } > "$symbols"

  # A .tbd is all the linker needs to record a weak load of the real framework path.
  mkdir -p "$fwdir"
  {
    echo "--- !tapi-tbd"
    echo "tbd-version: 4"
    echo "targets: [ arm64-ios ]"
    echo "install-name: /System/Library/PrivateFrameworks/$framework.framework/$framework"
    echo "current-version: 1"
    echo "compatibility-version: 1"
    echo "exports:"
    echo "  - targets: [ arm64-ios ]"
    echo "    symbols: [ $(sed "s/^/'/; s/$/'/" "$syms" | paste -sd, -) ]"
    echo "..."
  } > "$fwdir/$framework.tbd"

  "$SWIFTC" -emit-object -wmo -parse-as-library -module-name SpotifyGlassAutoMix \
    -target "$TARGET" -sdk "$SDK" -O -I "$WORK" "$@" \
    -o "$object" "$SRC/SGAutoMixLayout.swift" "$SRC/SGAutoMixPlan.swift" "$symbols"

  "$SWIFTC" -emit-library -module-name SpotifyGlassAutoMix -target "$TARGET" -sdk "$SDK" -I "$WORK" \
    -F "$WORK/frameworks" -Xlinker -weak_framework -Xlinker "$framework" \
    -Xlinker -install_name -Xlinker "@rpath/$dylib" -o "$OUT/Frameworks/$dylib" "$object"

  echo "    $OUT/Frameworks/$dylib"
  otool -L "$OUT/Frameworks/$dylib" | sed -n '2,4p' | sed 's/^/    /'
}

build full _SonicKit_MusicKit SpotifyGlassAutoMix.dylib -D SGAUTOMIX_FULL
build 26 _SonicKit_MusicKit_Packages SpotifyGlassAutoMix26.dylib

rm -rf "$WORK"
