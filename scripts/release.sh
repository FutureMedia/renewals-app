#!/bin/bash
# Publishes the version in Resources/Info.plist as a GitHub release with dist/Renewals.zip attached.
# Arguments go to "gh release create", for example --notes "What changed". Without any, GitHub writes the notes.
set -euo pipefail
cd "$(dirname "$0")/.."

version="$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)"
tag="v$version"
fail() { echo "$1" >&2; exit 1; }

git fetch --quiet --tags origin main
[[ -z "$(git status --porcelain)" ]] || fail "Commit your changes first."
[[ "$(git rev-parse HEAD)" == "$(git rev-parse origin/main)" ]] || fail "HEAD must match origin/main. Push or pull first."
[[ -z "$(git tag --list "$tag")" ]] || fail "$tag already exists. Raise CFBundleShortVersionString in Resources/Info.plist."

./scripts/test.sh
./scripts/build.sh
rm -f dist/Renewals.zip
ditto -c -k --norsrc --keepParent dist/Renewals.app dist/Renewals.zip

[[ $# -gt 0 ]] || set -- --generate-notes
gh release create "$tag" dist/Renewals.zip --target "$(git rev-parse HEAD)" --title "Renewals $version" "$@"
