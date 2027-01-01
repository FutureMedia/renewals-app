# Renewals

A Mac app that puts your subscriptions on a calendar, totals them in one currency and reminds you before they renew.
SwiftUI, no third-party dependencies, macOS 14 or later.

![The calendar window: January 2027 with its total, each renewal on its day and the upcoming payments](docs/screenshots/calendar.webp)

## Download

**[Download Renewals](https://github.com/FutureMedia/renewals-app/releases/latest/download/Renewals.zip)** for Apple
Silicon and Intel Macs, or see [all releases](https://github.com/FutureMedia/renewals-app/releases).

1. Unzip it and drag **Renewals** to your Applications folder.
2. Open it. The app is not notarized by Apple, so macOS blocks it the first time. Close that message.
3. Go to **System Settings › Privacy & Security**, scroll down and click **Open Anyway** next to Renewals.

macOS may ask again after you install an update.

## What it does

- Shows every renewal on a month calendar, with the month's total above it.
- Converts subscriptions in different currencies into one total.
- Sends a notification before a charge or the end of a free trial.
- Lives in the menu bar for a quick look at what is due next.
- Breaks spending down by month, category and payment method.
- Imports from spreadsheets, pasted text or App Store screenshots, and exports to CSV, iCalendar, PDF and JSON.
- Keeps your data in a file on your Mac. There is no account and no server.

## Menu bar

<img src="docs/screenshots/menu-bar.webp" alt="The menu bar panel with a compact calendar and the next five payments" width="376">

Click the calendar icon in the menu bar to see:

- This month's total and a compact calendar. Days with a charge are tinted in the subscription's colour, and today is
  outlined. Hover over a day to see what is due.
- The next five payments within 60 days, each with how soon it is. Click one to edit it.
- Buttons to open the main window, add a subscription or quit.

The app keeps running there after you close the window. You can also hide the Dock icon, open the app at login, or
turn the menu bar icon off.

## Calendar

- Each day shows the icons of what renews on it. Yearly, quarterly, one-time and trial-ending days are labelled.
- Click a day for its payments, with converted amounts for foreign currencies, or to add a subscription on that date.
- The sidebar lists what is still to come in the month, then what has been paid.
- Click the total on the current month to switch to what is still to pay.
- A badge calls the month **light**, **regular** or **expensive**. It compares the month with the average of that
  year's months that have charges, and anything more than 20% below or above counts as light or expensive.
- With a budget set, a bar shows how much is left or how far over you are.

## Adding a subscription

Press `⌘N` or the **+** button, then pick one of 126 known services or type any name. A known service fills in its
logo, colour, website and category. You then say how it is billed and what it costs.

| Setting | Options |
| --- | --- |
| Billing | Weekly, monthly, quarterly, yearly, one-time, or every *n* days, weeks, months or years |
| Price | Any currency in the exchange rate table |
| Free trial | 7, 14, 30, 90 days or a custom length |
| End date | Nothing is charged on or after it |
| Reminder | The app default, never, on the day, or 1 to 30 days before |
| Organisation | List, category, payment method, website and notes |
| Icon | Logo, emoji, symbol or your own image, plus a colour |

### Changing and cancelling

- **Price changes:** add a new price with the date it starts. Earlier payments stay at the old price.
- **Mark as Cancelled:** ends the subscription after the period already paid for, or at the end of the trial. Its
  history stays in your statistics.
- **Delete:** removes the subscription and its past payments.
- The editor also shows the next payment date, the cost over the next 12 months and what you have paid so far.

## All subscriptions

A searchable list with each subscription's next payment, billing cycle and price. Sort it by next payment, name,
yearly cost, category or payment method. Ended subscriptions are hidden until you turn on **Show ended**.
Right-click a row to edit, cancel or delete it.

## Statistics

- **By month:** a radial chart of the year next to the twelve monthly totals.
- **By category** or **by payment method:** a donut chart with amounts and shares.
- The year's total (a forecast for the current year) with its change from the year before, the average month and the
  peak month.
- A **PDF report** for any date range.

## Lists, categories and budgets

Subscriptions can be split into lists (it starts with *Personal* and *Work*), and the toolbar picker shows one list or
all of them. Set a monthly budget for everything and for each list. Categories and payment methods can be renamed,
added and removed in Settings, and each category has its own chart colour.

## Reminders

Reminders are ordinary macOS notifications, sent 1 day before at 09:00 unless you change it. Each subscription can
override the number of days. A trial reminder tells you the date to cancel before to avoid paying.

macOS asks for permission the first time there is something to schedule. The app queues the next 60 reminders and
tops the queue up while it is running, so leave it in the menu bar if you rely on them.

## Import

Press `⌘I`, then drop a file or paste text. The app accepts:

- **CSV or tab-separated files**, for example from Google Sheets or Notion. It needs a name column and a price column,
  and also reads currency, billing, dates, trial, category, list, payment method, website and notes.
- **Plain text**, one subscription per line:

      Netflix 15.99 USD monthly 2027-01-12
      1Password $35.88/year, Feb 3

- **Screenshots of your App Store subscriptions.** The text is recognised on your Mac.

You review the results before anything is added. Names already in your library are unticked, and you are asked for
the billing cycle wherever the source does not give one.

## Export and backup

| Format | What you get |
| --- | --- |
| CSV | A spreadsheet of all subscriptions, with their current price |
| ICS | Repeating calendar events with alarms, for Apple Calendar, Google Calendar and others |
| PDF | A report of the payments in a date range, with totals by category |
| JSON | A full backup that you can restore from Settings › Data |

The ICS file is a snapshot, so export it again after changes. The JSON backup does not include custom icon images.

## Updates

Once a day the app checks GitHub for a newer release. It notifies you once per version and shows a download link in the
menu bar panel and in Settings › General. To update, download the new version and replace the app in Applications. Your
subscriptions and settings stay.

Use **Renewals › Check for Updates…** to check at any time. You can turn the daily check off in Settings.

## How it works

**Charges are calculated, not stored.** A subscription records its start date, cycle, trial, end date and price
history. Every calendar, total and chart is worked out from these. Dates have no time zone, and month-end dates do not
drift: a charge on the 31st falls on the last day of shorter months, then returns to the 31st.

**Currencies.** Rates come from [Exchange Rate API](https://www.exchangerate-api.com) and refresh at most once a day.
A snapshot ships with the app for use until the first download. All totals, including past months, use the latest
rates, so they may differ slightly from what your bank charged.

**Data.** The library is one JSON file, by default in `~/Library/Application Support/Renewals`. In Settings › Data you
can move it to iCloud Drive or Dropbox and pick the same folder on another Mac. If two Macs change it at once, or the
file cannot be read, the other copy is renamed and kept in that folder.

**Privacy.** The app goes online for three things:

- Daily exchange rates from open.er-api.com.
- Service icons, from each service's own website or Google's favicon service. You can turn this off in Settings.
- The latest version number, from GitHub. You can turn this off in Settings.

Your prices and dates are never sent to any of them. If you keep the library in a synced folder, that service syncs it.

## Keyboard shortcuts

| Keys | Action |
| --- | --- |
| `⌘N` | New subscription |
| `⌘I` | Import |
| `⌘1` `⌘2` `⌘3` | Calendar, All, Statistics |
| `⌘←` `⌘→` | Previous or next month |
| `⌘T` | Back to this month |
| `⌘,` | Settings |

## Build and run

    ./scripts/build.sh          # builds dist/Renewals.app for Apple Silicon and Intel (add "debug" for a faster build)
    open dist/Renewals.app
    ./scripts/test.sh           # core tests

The Command Line Tools are enough; Xcode is not required. `scripts/env.sh` explains the SDK choice.
`swift scripts/icon.swift out.iconset` redraws the app icon.

## Release

1. Raise `CFBundleShortVersionString` in `Resources/Info.plist`, for example to `1.1.0`. Always use three numbers.
2. Commit and push to `main`.
3. Run `./scripts/release.sh --notes "What changed"`. It runs the tests, builds the app and publishes it as `v1.1.0`.

The script needs the [GitHub CLI](https://cli.github.com), signed in. Installed copies see the release at their next
daily check.

## Development

- `Sources/Renewals/Core`: dates, billing, totals, import and export. No UI, covered by the tests.
- `Sources/Renewals/UI`: the store, reminders, logos and SwiftUI views.
- `Resources`: Info.plist, icon, and a snapshot of exchange rates used until the first download.
- Set `RENEWALS_DATA_DIR` to run against a throwaway library with notifications off.
