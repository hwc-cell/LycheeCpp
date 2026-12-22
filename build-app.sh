#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"
output="${1:-$(pwd)/dist}"
if [ "$#" -gt 0 ]; then shift; fi
mkdir -p "$output"
output="$(cd "$output" && pwd)"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/lycheecpp-app.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT

# Build one slice for each supported Mac architecture.
for architecture in arm64 x86_64; do
    swift build --configuration release --arch "$architecture" "$@"
    binaries="$(swift build --configuration release --arch "$architecture" "$@" --show-bin-path)"
    cp "$binaries/LycheeCpp" "$scratch/LycheeCpp-$architecture"
done

app="$scratch/LycheeCpp.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$scratch/AppIcon.iconset"
lipo -create "$scratch/LycheeCpp-arm64" "$scratch/LycheeCpp-x86_64" -output "$app/Contents/MacOS/LycheeCpp"
cp Assets/Info.plist "$app/Contents/Info.plist"

for size in 16 32 128 256 512; do
    sips -z "$size" "$size" Assets/AppIcon.png \
        --out "$scratch/AppIcon.iconset/icon_${size}x${size}.png" >/dev/null
    sips -z "$((size * 2))" "$((size * 2))" Assets/AppIcon.png \
        --out "$scratch/AppIcon.iconset/icon_${size}x${size}@2x.png" >/dev/null
done
# Assemble the icon and include both license notices.
xcrun swift -module-cache-path "$scratch/SwiftModuleCache" Scripts/MakeIcon.swift \
    "$scratch/AppIcon.iconset" "$app/Contents/Resources/AppIcon.icns"
cp Assets/Icons/*.png "$app/Contents/Resources/"
cp LICENSE "$app/Contents/Resources/LICENSE"
cp Assets/SwiftTerm-LICENSE.txt "$app/Contents/Resources/SwiftTerm-LICENSE.txt"
ditto "$binaries/SwiftTerm_SwiftTerm.bundle" "$app/Contents/Resources/SwiftTerm_SwiftTerm.bundle"
# Remove linker debug maps with machine-specific paths before signing.
xcrun strip -S "$app/Contents/MacOS/LycheeCpp"
codesign --force --sign - "$app"
ditto "$app" "$output/LycheeCpp.app"
printf '%s\n' "$output/LycheeCpp.app"
