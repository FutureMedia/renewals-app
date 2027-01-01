#!/bin/bash
# Builds dist/Renewals.app. Pass "debug" for a faster, unoptimised build.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/env.sh
config="${1:-release}"

swift build -c "$config" --product Renewals
bin="$(swift build -c "$config" --show-bin-path)"

app=dist/Renewals.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin/Renewals" "$app/Contents/MacOS/"
cp Resources/Info.plist "$app/Contents/"
cp Resources/rates.json Resources/AppIcon.icns "$app/Contents/Resources/"
codesign --force --sign - "$app"
echo "Built $app"
