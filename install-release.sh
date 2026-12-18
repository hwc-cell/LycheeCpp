#!/bin/bash
set -euo pipefail

bundle="${1:-$(dirname "$0")/dist/LycheeCpp.app}"
root="${2:-/Applications/LycheeCpp}"
plist="$bundle/Contents/Info.plist"
identifier="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$plist")"
version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$plist")"

build="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$plist")"
if [[ ! "$build" =~ ^[0-9]+$ || "$identifier" != local.lycheecpp.editor || ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    printf 'Invalid LycheeCpp release: %s\n' "$bundle" >&2
    exit 1
fi
codesign --verify --strict "$bundle"
mkdir -p "$root"
staging="$(mktemp -d "$root/.lycheecpp.XXXXXX")"
version_directory=""
trap 'rm -rf "$staging"; if [[ -n "$version_directory" ]]; then rmdir "$version_directory" 2>/dev/null || true; fi' EXIT

ditto "$bundle" "$staging/LycheeCpp.app"
codesign --verify --strict "$staging/LycheeCpp.app"
destination="$root/$version"
if [[ -d "$destination" ]]; then
    existing="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$destination/LycheeCpp.app/Contents/Info.plist")"
    if [[ "$existing" != "$build" ]]; then destination="$root/$version-build.$build"; fi
fi
archive="$destination/LycheeCpp.app"
if mkdir "$destination" 2>/dev/null; then
    version_directory="$destination"
    mv "$staging/LycheeCpp.app" "$archive"
    version_directory=""
elif ! diff -qr "$staging/LycheeCpp.app" "$archive" >/dev/null; then
    printf 'An existing release differs from this build: %s\n' "$archive" >&2
    exit 1
fi
codesign --verify --strict "$archive"
printf '%s\n' "$archive"

# A custom output folder is for archive-only exports.
if [[ "$root" == /Applications/LycheeCpp ]]; then
    xcrun swift "$(dirname "$0")/Scripts/InstallCurrent.swift" "$archive"
    codesign --verify --strict /Applications/LycheeCpp.app
    /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f /Applications/LycheeCpp.app
    printf '%s\n' /Applications/LycheeCpp.app
fi
