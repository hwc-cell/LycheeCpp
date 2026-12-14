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
# An ICNS file contains tagged PNG representations at each Finder and Dock size.
xcrun python3 - "$scratch/AppIcon.iconset" "$app/Contents/Resources/AppIcon.icns" <<'PYTHON'
from pathlib import Path
from struct import pack
from sys import argv

iconset, destination = map(Path, argv[1:])
representations = [
    (16, "", b"icp4"), (32, "", b"icp5"), (128, "", b"ic07"),
    (256, "", b"ic08"), (512, "", b"ic09"), (16, "@2x", b"ic11"),
    (32, "@2x", b"ic12"), (128, "@2x", b"ic13"),
    (256, "@2x", b"ic14"), (512, "@2x", b"ic10"),
]
chunks = []
for size, scale, tag in representations:
    png = (iconset / f"icon_{size}x{size}{scale}.png").read_bytes()
    chunks.append(pack(">4sI", tag, len(png) + 8) + png)
body = b"".join(chunks)
destination.write_bytes(pack(">4sI", b"icns", len(body) + 8) + body)
PYTHON
codesign --force --sign - "$app"
ditto "$app" "$output/LycheeCpp.app"
printf '%s\n' "$output/LycheeCpp.app"
