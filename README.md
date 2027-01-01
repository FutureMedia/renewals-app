# Renewals

A Mac app that puts your subscriptions on a calendar, totals them in one currency and reminds you before they renew.
SwiftUI, no third-party dependencies, macOS 14 or later.

## Build and run

    ./scripts/build.sh          # builds dist/Renewals.app (add "debug" for a faster build)
    open dist/Renewals.app
    ./scripts/test.sh           # core tests

The Command Line Tools are enough; Xcode is not required. `scripts/env.sh` explains the SDK choice.
`swift scripts/icon.swift out.iconset` redraws the app icon.

## Layout

- `Sources/Renewals/Core`: dates, billing, totals, import and export. No UI, covered by the tests.
- `Sources/Renewals/UI`: the store, reminders, logos and SwiftUI views.
- `Resources`: Info.plist, icon, and a snapshot of exchange rates used until the first download.

## Data

- The library is one JSON file, by default in `~/Library/Application Support/Renewals`. Settings › Data moves it, for
  example into iCloud Drive to share it between Macs.
- Set `RENEWALS_DATA_DIR` to run against a throwaway library with notifications off.
- Network use: daily rates from open.er-api.com, and service icons from each service's own site or Google's favicon
  service. Icons can be turned off in Settings. Nothing about prices or dates leaves the Mac.
