#!/bin/bash
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
out="$root/dist/macos"
mkdir -p "$out"
swift build --package-path "$root/macos" -c release --arch arm64 --arch x86_64
bin="$(swift build --package-path "$root/macos" -c release --arch arm64 --arch x86_64 --show-bin-path)"
stage="$(mktemp -d "$out/stage.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
app="$stage/Cue Teams.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin/CueTeamsMac" "$app/Contents/MacOS/CueTeamsMac"
lipo "$app/Contents/MacOS/CueTeamsMac" -verify_arch arm64 x86_64
strip -x "$app/Contents/MacOS/CueTeamsMac"
cp "$root/macos/Resources/Info.plist" "$app/Contents/Info.plist"
swift "$root/macos/Scripts/create_icon.swift" "$app/Contents/Resources/AppIcon.icns"
cp "$root/LICENSE" "$app/Contents/Resources/LICENSE"
cp "$root/ATTRIBUTION.md" "$app/Contents/Resources/ATTRIBUTION.md"
cp "$root/macos/README.md" "$app/Contents/Resources/START-HERE.md"
codesign --force --sign - --identifier local.cueteams.macos "$app"
codesign --verify --deep --strict "$app"
"$app/Contents/MacOS/CueTeamsMac" --self-test
ditto -c -k --sequesterRsrc --keepParent "$app" "$out/Cue-Teams-macOS-universal.zip"
ln -s /Applications "$stage/Applications"
hdiutil create -volname "Cue Teams" -srcfolder "$stage" -ov -format UDZO "$out/Cue-Teams-macOS-universal.dmg"
ditto "$app" "$out/Cue Teams.app"
(cd "$out" && shasum -a 256 Cue-Teams-macOS-universal.zip Cue-Teams-macOS-universal.dmg > SHA256SUMS-macOS.txt)
echo "Universal app, ZIP, DMG and checksums are ready in dist/macos."
