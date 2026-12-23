#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
if [ "$(uname -s)" != Darwin ]; then
    printf '%s\n' "The native Grapher app requires macOS." >&2
    exit 1
fi

compiler=${FPR:-fpr}
output=${1:-"$PWD/build/native"}
mkdir -p "$output"
output=$(cd "$output" && pwd -P)
scratch=$(mktemp -d "$output/build.XXXXXX")
trap 'rm -rf "$scratch"' EXIT

if ! "$compiler" build native/main.fpr --embed --with native/bridge.c \
    --link -Wl,-exported_symbol,_grapher_run -o "$scratch/libGrapher.dylib"; then
    printf '%s\n' "Grapher needs an FP-RISC compiler with 'fpr build --embed' support. Use FPR and FPR_HOME to select an embedding-capable checkout." >&2
    exit 1
fi
swiftc -swift-version 6 -parse-as-library -module-cache-path "$scratch/swift-cache" \
    -import-objc-header native/bridge.h -L "$scratch" -lGrapher \
    -Xlinker -rpath -Xlinker @executable_path/../Frameworks \
    native/Transport.swift native/Grapher.swift -o "$scratch/FPRGrapher"

app="$output/FP-RISC Grapher.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Frameworks" "$app/Contents/Resources"
install -m 644 native/Info.plist "$app/Contents/Info.plist"
install -m 644 native/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
install -m 755 "$scratch/FPRGrapher" "$app/Contents/MacOS/FPRGrapher"
library="$app/Contents/Frameworks/libGrapher.dylib"
install -m 755 "$scratch/libGrapher.dylib" "$library"
codesign --force --sign - "$library" >&2
codesign --force --sign - "$app" >&2
# Mark the bundle as updated after replacing its resources.
touch "$app"
printf '%s\n' "$app"
