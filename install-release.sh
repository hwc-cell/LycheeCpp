#!/bin/bash
set -euo pipefail

bundle="${1:-$(dirname "$0")/dist/LycheeCpp.app}"
root="${2:-/Applications/LycheeCpp}"
plist="$bundle/Contents/Info.plist"
identifier="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$plist")"
version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$plist")"

if [[ "$identifier" != local.lycheecpp.editor || ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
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
if ! mkdir "$root/$version"; then
    printf 'Cannot reserve a new release directory: %s\n' "$root/$version" >&2
    exit 1
fi
version_directory="$root/$version"
mv "$staging/LycheeCpp.app" "$version_directory/LycheeCpp.app"
printf '%s\n' "$version_directory/LycheeCpp.app"
version_directory=""
