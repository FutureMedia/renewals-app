import SwiftUI

struct MenuBarView: View {
    @Environment(Store.self) private var store
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let ledger = Ledger(subs: store.library.subscriptions, currency: store.library.currency, rates: store.rates)
        let month = store.today.startOfMonth
        let charges = ledger.charges(from: month, through: month.endOfMonth)
        let upcoming = ledger.charges(from: store.today, through: store.today.adding(days: 60)).prefix(5)
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(month.monthTitle).font(.headline)
                Spacer()
                Text(store.money(charges.total)).font(.system(.title3, design: .rounded).weight(.bold)).monospacedDigit()
            }
            MonthGrid(month: month, charges: Dictionary(grouping: charges, by: \.day), compact: true)
            Divider()
            if upcoming.isEmpty { Text("Nothing due in the next 60 days").foregroundStyle(.secondary) }
            ForEach(Array(upcoming)) { c in
                Button {
                    show()
                    store.editing = c.sub
                } label: {
                    HStack(spacing: 10) {
                        SubIconView(sub: c.sub, size: 24)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(c.sub.name).lineLimit(1)
                            Text(c.endsTrial ? "Trial ends \(c.day.relative(to: store.today).lowercased())" : c.day.relative(to: store.today))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(store.money(c.amount, c.sub.currency)).monospacedDigit()
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            Divider()
            if let version = store.updates.available {
                Link("Download Renewals \(version)", destination: Updates.page)
            }
            HStack {
                Button("Open Renewals") { show() }
                Button("Add…") {
                    show()
                    store.adding = .init(day: store.today)
                }
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
        }
        .padding(16)
        .frame(width: 310)
    }

    private func show() {
        openWindow(id: "main")
        NSApp.activate()
    }
}
