#!/bin/sh
set -e
# Builds the AutoMix satellite for this Mac and the driver that calls it.
#
#   harness/automix/build.sh
#
# SonicKit is a private framework of the host too (macOS 26+ ships
# _SonicKit_MusicKit), so the same Swift sources build for macOS against the
# host's copy instead of a device. Interface27.swift is compiled to a
# .swiftmodule under the framework's own module name, the satellite is linked
# against a generated .tbd that names only the symbols its object references
# (a weak load, exactly as scripts/build-automix-extension.sh does for iOS),
# and main.swift is the driver: it dlopens the dylib, resolves
# SGAutoMixPlannerMissing / SGAutoMixPlan with dlsym, and runs the cases.
#
# Harness only: nothing here touches tweak/ or extension/.
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
SRC="$ROOT/extension/AutoMix"
OUT=${OUT:-$(dirname "$0")/build}
MODULE=_SonicKit_MusicKit_Packages
FRAMEWORK=_SonicKit_MusicKit
TARGET=arm64-apple-macos26.0
SDK=$(xcrun --sdk macosx --show-sdk-path)
SWIFTC=$(xcrun --sdk macosx --find swiftc)
FRAMEWORK_PATH="/System/Library/PrivateFrameworks/$FRAMEWORK.framework/$FRAMEWORK"

rm -rf "$OUT"
mkdir -p "$OUT/frameworks/$FRAMEWORK.framework"

echo "==> compiling $MODULE.swiftmodule (macOS)"
"$SWIFTC" -emit-module -parse-as-library -module-name "$MODULE" -target "$TARGET" -sdk "$SDK" -O \
    -emit-module-path "$OUT/$MODULE.swiftmodule" "$SRC/Interface27.swift"

# One variant: <name> <extra symbols file or empty> <dylib>
build_satellite() {
    name="$1"; extra="$2"; dylib="$3"
    probe="$OUT/$name.probe.o"
    object="$OUT/$name.o"
    syms="$OUT/$name.syms"
    symbols="$OUT/$name-symbols.swift"

    echo "==> $dylib"
    printf 'let SGAMXWeakSymbols: [String] = []\n' > "$OUT/$name-empty.swift"
    "$SWIFTC" -emit-object -wmo -parse-as-library -module-name SpotifyGlassAutoMix \
        -target "$TARGET" -sdk "$SDK" -O -I "$OUT" -D SGAUTOMIX_FULL \
        -o "$probe" "$SRC/SGAutoMixLayout.swift" "$SRC/SGAutoMixPlan.swift" "$OUT/$name-empty.swift"

    nm -u "$probe" | awk '{print $NF}' | grep '^_\$s015_SonicKit_Music' | sort -u > "$syms"
    if [ -n "$extra" ]; then cat "$extra" >> "$syms"; fi

    {
        echo "let SGAMXWeakSymbols: [String] = ["
        sed 's/^/    "/; s/$/",/' "$syms"
        echo "]"
    } > "$symbols"

    {
        echo "--- !tapi-tbd"
        echo "tbd-version: 4"
        echo "targets: [ arm64-macos ]"
        echo "install-name: $FRAMEWORK_PATH"
        echo "current-version: 1"
        echo "compatibility-version: 1"
        echo "exports:"
        echo "  - targets: [ arm64-macos ]"
        echo "    symbols: [ $(grep -v '^_\$s015_SonicKit_MusicB9_Packages99' "$syms" | sed "s/^/'/; s/$/'/" | paste -sd, -) ]"
        echo "..."
    } > "$OUT/frameworks/$FRAMEWORK.framework/$FRAMEWORK.tbd"

    "$SWIFTC" -emit-object -wmo -parse-as-library -module-name SpotifyGlassAutoMix \
        -target "$TARGET" -sdk "$SDK" -O -I "$OUT" -D SGAUTOMIX_FULL \
        -o "$object" "$SRC/SGAutoMixLayout.swift" "$SRC/SGAutoMixPlan.swift" "$symbols"

    "$SWIFTC" -emit-library -module-name SpotifyGlassAutoMix -target "$TARGET" -sdk "$SDK" -I "$OUT" \
        -F "$OUT/frameworks" -Xlinker -weak_framework -Xlinker "$FRAMEWORK" \
        -Xlinker -install_name -Xlinker "@rpath/$dylib" -o "$OUT/$dylib" "$object"
}

build_satellite full "" SpotifyGlassAutoMix.dylib

# A variant whose weak-symbol list names one symbol the system cannot have, so
# SGAutoMixPlannerMissing has something to report (the failure path the tweak
# takes when an OS lacks part of SonicKit).
printf '%s\n' '_$s015_SonicKit_MusicB9_Packages99SGAutoMixHarnessAbsentSymbol' > "$OUT/absent.txt"
build_satellite missing "$OUT/absent.txt" SpotifyGlassAutoMix-missing.dylib

echo "==> driver"
"$SWIFTC" -O -target "$TARGET" -sdk "$SDK" -o "$OUT/automix-harness" "$(dirname "$0")/main.swift"
echo "built $OUT/automix-harness"
