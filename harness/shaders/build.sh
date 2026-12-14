#!/bin/sh
# Builds the Chroma shader render harness (macOS, Metal). Harness-only: it never
# touches the tweak sources it reads.
set -eu
cd "$(dirname "$0")"
mkdir -p out
xcrun clang -fobjc-arc -O1 -g -Wno-deprecated-declarations \
    -framework Foundation -framework Metal -framework CoreGraphics \
    -framework ImageIO -framework CoreFoundation \
    render.m -o render
echo "built $PWD/render"
