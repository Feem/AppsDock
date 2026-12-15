#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p dist
work="$(mktemp -d "${TMPDIR:-/tmp}/AppsDockBuild.XXXXXX")"
trap 'rm -rf -- "$work"' EXIT
app="$PWD/dist/AppsDock.app"
if [[ -e "$app" ]]; then
    [[ ! -L "$app" && "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" == local.appsdock.grid ]] || {
        echo 'dist 下已有同名项目，已停止构建。' >&2; exit 1
    }
fi
cache="${TMPDIR:-/tmp}/AppsDockModuleCache"
swift=(xcrun swiftc -module-cache-path "$cache" -target "$(uname -m)-apple-macosx14.0" -warnings-as-errors)
stage="$work/AppsDock.app"
mkdir -p "$stage/Contents/MacOS" "$stage/Contents/Resources"
plutil -lint Info.plist
cp Info.plist "$stage/Contents/"
"${swift[@]}" Sources/AppsDockIcon.swift Tools/MakeIcon.swift -o "$work/MakeIcon"
"$work/MakeIcon" "$stage/Contents/Resources/AppsDock.icns"
"${swift[@]}" -O -whole-module-optimization Sources/*.swift -o "$stage/Contents/MacOS/AppsDock"
codesign --force --sign - --timestamp=none "$stage"
codesign --verify --strict --deep "$stage"
if [[ -e "$app" ]]; then mv "$app" "$work/previous.app"; fi
if ! mv "$stage" "$app"; then
    if [[ -e "$work/previous.app" ]]; then mv "$work/previous.app" "$app"; fi
    exit 1
fi
ditto -c -k --keepParent "$app" "$PWD/dist/AppsDock-macOS14-$(uname -m).zip"
printf 'Built %s\n' "$app"
