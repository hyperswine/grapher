#!/bin/sh
set -eu
cd "$(dirname "$0")/.."

app=${1:-"$PWD/build/native/FP-RISC Grapher.app"}
frameworks=$(cd "$app/Contents/Frameworks" && pwd -P)
codesign --verify --deep --strict "$app"
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT

swiftc -D GRAPHER_SMOKE -swift-version 6 -parse-as-library -module-cache-path "$scratch/swift-cache" \
    -import-objc-header native/bridge.h -L "$frameworks" -lGrapher \
    -Xlinker -rpath -Xlinker "$frameworks" \
    native/Transport.swift native/Grapher.swift native/Smoke.swift -o "$scratch/smoke"
"$scratch/smoke"
