#!/bin/zsh
# Builds "Photos Workflow.app" in the workflow folder from dev/helper: a universal binary,
# signed with Developer ID and the hardened runtime, as notarisation requires.
#
# The signature has to stay the same identity for macOS to keep the helper's Photos permission
# across builds: an ad-hoc signed build loses it every time it's rebuilt.
#
# Usage: dev/build-helper.sh [signing identity]
set -euo pipefail

dev=${0:A:h}
workflow=${dev:h}
src=$dev/helper
app="$workflow/Photos Workflow.app"
identity=${1:-"Developer ID Application: Carl Smith (69PAZ9UCDT)"}
build=$(mktemp -d)
trap 'rm -rf "$build"' EXIT

for arch in arm64 x86_64; do
  swiftc -O -swift-version 5 -target $arch-apple-macos13 -o "$build/$arch" $src/*.swift
done

rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp "$src/Info.plist" "$app/Contents/Info.plist"
lipo -create -output "$app/Contents/MacOS/photos-workflow" "$build/arm64" "$build/x86_64"
codesign --force --timestamp --options runtime --entitlements "$src/entitlements.plist" \
  --sign "$identity" "$app"
codesign --verify --strict "$app"
echo "Built $app"
