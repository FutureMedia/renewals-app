import SwiftUI

struct AllView: View {
    enum Sort: String, CaseIterable, Identifiable {
        case next = "Next payment", name = "Name", price = "Yearly cost", category = "Category", payment = "Payment method"
        var id: Self { self }
    }

    @Environment(Store.self) private var store
    @AppStorage("sort") private var sort = Sort.next
    @State private var query = ""
    @State private var showEnded = false
    @State private var deleting: Subscription?

    var body: some View {
        let subs = results
        Group {
            if store.library.subscriptions.isEmpty {
                EmptyLibraryView()
            } else if subs.isEmpty {
                ContentUnavailableView("Nothing matches", systemImage: "magnifyingglass",
                                       description: Text(query.isEmpty ? "There is nothing active in this list." : "Try another name, category or payment method."))
            } else {
                List(subs) { sub in
                    Button { store.editing = sub } label: { SubRow(sub: sub) }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Edit…") { store.editing = sub }
                            Button(sub.end == nil ? "Mark as Cancelled" : "Mark as Active") { store.toggleCancelled(sub) }
                            Divider()
                            Button("Delete…", role: .destructive) { deleting = sub }
                        }
                }
                .listStyle(.inset)
            }
        }
        .safeAreaInset(edge: .top) {
            HStack {
                Text("\(subs.count) \(subs.count == 1 ? "subscription" : "subscriptions")").foregroundStyle(.secondary)
                Spacer()
                Toggle("Show ended", isOn: $showEnded)
                Picker("Sort by", selection: $sort) { ForEach(Sort.allCases) { Text($0.rawValue).tag($0) } }.fixedSize()
            }
            .padding(.horizontal, 20).padding(.vertical, 10)
            .background(.bar)
        }
        .searchable(text: $query, prompt: "Search")
        .confirmDelete($deleting) { store.delete($0) }
    }

    private var results: [Subscription] {
        let lib = store.library, today = store.today
        let hits = store.filtered.filter { s in
            (showEnded || s.status(on: today) != .ended) &&
                (query.isEmpty || [s.name, s.notes, lib.category(s.categoryID)?.name ?? "", lib.payment(s.paymentID)?.name ?? "", lib.list(s.listID)?.name ?? ""]
                    .contains { $0.localizedCaseInsensitiveContains(query) })
        }
        let next = Dictionary(uniqueKeysWithValues: hits.map { ($0.id, $0.nextCharge(onOrAfter: today)?.ordinal ?? .max) })
        func byNext(_ a: Subscription, _ b: Subscription) -> Bool { (next[a.id]!, a.name) < (next[b.id]!, b.name) }
        switch sort {
        case .next: return hits.sorted(by: byNext)
        case .name: return hits.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case .price: return hits.sorted { store.yearly($0) > store.yearly($1) }
        case .category: return hits.sorted { (lib.category($0.categoryID)?.name ?? "~", $0.name) < (lib.category($1.categoryID)?.name ?? "~", $1.name) }
        case .payment: return hits.sorted { (lib.payment($0.paymentID)?.name ?? "~", $0.name) < (lib.payment($1.paymentID)?.name ?? "~", $1.name) }
        }
    }
}

extension Store {
    /// What the subscription costs over the next 12 months, in the library's currency.
    func yearly(_ sub: Subscription) -> Double {
        Ledger(subs: [sub], currency: library.currency, rates: rates).charges(from: today, through: today.adding(months: 12).adding(days: -1)).total
    }
}

private struct SubRow: View {
    @Environment(Store.self) private var store
    let sub: Subscription

    var body: some View {
        let lib = store.library
        let next = sub.nextCharge(onOrAfter: store.today)
        HStack(spacing: 12) {
            SubIconView(sub: sub, size: 34)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(sub.name).fontWeight(.medium)
                    if let badge { Text(badge).font(.caption2.weight(.semibold)).padding(.horizontal, 7).padding(.vertical, 2).background(.quaternary, in: .capsule) }
                }
                Text([lib.category(sub.categoryID)?.name, lib.payment(sub.paymentID)?.name, lib.list(sub.listID)?.name].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(next.map { $0.relative(to: store.today) } ?? "—")
                Text(sub.cycle.label).font(.caption).foregroundStyle(.secondary)
            }
            VStack(alignment: .trailing, spacing: 2) {
                Text(store.money(sub.price(on: next ?? store.today), sub.currency)).fontWeight(.medium)
                if sub.currency != lib.currency {
                    Text("≈ \(store.money(store.rates.convert(sub.price(on: next ?? store.today), from: sub.currency, to: lib.currency)))").font(.caption).foregroundStyle(.secondary)
                }
            }
            .monospacedDigit().frame(minWidth: 110, alignment: .trailing)
        }
        .padding(.vertical, 6)
        .contentShape(.rect)
    }

    private var badge: String? {
        switch sub.status(on: store.today) {
        case .active: nil
        case .trial: "Trial until \(sub.firstCharge.short)"
        case .cancelled: "Cancelled, ends \(sub.end!.short)"
        case .ended: "Ended"
        }
    }
}

extension View {
    func confirmDelete(_ sub: Binding<Subscription?>, action: @escaping (Subscription) -> Void) -> some View {
        confirmationDialog("Delete “\(sub.wrappedValue?.name ?? "")”?",
                           isPresented: Binding(get: { sub.wrappedValue != nil }, set: { if !$0 { sub.wrappedValue = nil } }),
                           presenting: sub.wrappedValue) { s in
            Button("Delete", role: .destructive) { action(s) }
        } message: { _ in
            Text("Its past payments disappear from your statistics too. To keep them, mark it as cancelled instead.")
        }
    }
}
