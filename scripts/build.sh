#!/bin/bash
# Builds dist/Renewals.app for Apple Silicon and Intel. Pass "debug" for a faster build for this Mac only.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/env.sh
config="${1:-release}"

archs=()
[[ "$config" == release ]] && archs=(--arch arm64 --arch x86_64)
swift build -c "$config" ${archs[@]+"${archs[@]}"} --product Renewals
bin="$(swift build -c "$config" ${archs[@]+"${archs[@]}"} --show-bin-path)"

app=dist/Renewals.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin/Renewals" "$app/Contents/MacOS/"
cp Resources/Info.plist "$app/Contents/"
version="$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)"
plutil -replace CFBundleVersion -string "$version" "$app/Contents/Info.plist"
cp Resources/rates.json Resources/AppIcon.icns "$app/Contents/Resources/"
codesign --force --sign - "$app"
echo "Built $app $version"
