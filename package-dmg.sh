#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

app="$PWD/dist/LycheeCpp.app"
plist="$app/Contents/Info.plist"
version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$plist")"
if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    printf 'Invalid release version.\n' >&2
    exit 1
fi
if ! cmp -s Assets/Info.plist "$plist"; then
    printf 'Build LycheeCpp again to match the current release metadata.\n' >&2
    exit 1
fi
codesign --verify --deep --strict "$app"
architectures="$(lipo -archs "$app/Contents/MacOS/LycheeCpp")"
if [[ " $architectures " != *" arm64 "* || " $architectures " != *" x86_64 "* ]]; then
    printf 'Expected a universal macOS application.\n' >&2
    exit 1
fi

filename="LycheeCpp-$version-macOS-universal.dmg"
scratch="$(mktemp -d "$PWD/dist/.packaging.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
mkdir "$scratch/contents"
ditto --noextattr --noacl --norsrc "$app" "$scratch/contents/LycheeCpp.app"
codesign --verify --deep --strict "$scratch/contents/LycheeCpp.app"
ln -s /Applications "$scratch/contents/Applications"
hdiutil create -quiet -volname "LycheeCpp $version" -srcfolder "$scratch/contents" \
    -fs HFS+ -format UDZO -imagekey zlib-level=9 "$scratch/$filename"
hdiutil verify -quiet "$scratch/$filename"
mv -f "$scratch/$filename" "$PWD/dist/$filename"
printf '%s\n' "$PWD/dist/$filename"
