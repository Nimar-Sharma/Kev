#!/bin/sh
set -eu
cd "$(dirname "$0")"
swift build "$@"
binary_dir=$(swift build "$@" --show-bin-path)
app="Kev.app"
staging=$(mktemp -d "${TMPDIR:-/tmp}/kev-app.XXXXXX")
trap 'rm -rf "$staging"' EXIT
staged_app="$staging/$app"
mkdir -p "$staged_app/Contents/MacOS"
cp Info.plist "$staged_app/Contents/Info.plist"
cp "$binary_dir/Kev" "$staged_app/Contents/MacOS/Kev"
codesign --force --sign - "$staged_app"
codesign --verify --strict "$staged_app"
ditto --norsrc "$staged_app" "$app"
xattr -d com.apple.FinderInfo "$app" 2>/dev/null || true
codesign --verify "$app"
ditto -c -k --norsrc --keepParent "$staged_app" Kev.zip
printf '%s/%s\n' "$PWD" "$app" "$PWD" Kev.zip
