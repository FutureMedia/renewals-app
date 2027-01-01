import AppKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor
enum Export {
    static func csv(_ store: Store) {
        // The byte-order mark makes Excel read accents and currency signs correctly.
        save("Subscriptions.csv", .commaSeparatedText, Data(("\u{FEFF}" + Exporter.csv(store.library)).utf8), store)
    }

    static func ics(_ store: Store) {
        save("Renewals.ics", UTType("com.apple.ical.ics") ?? .data, Data(Exporter.ics(store.library, today: store.today).utf8), store)
    }

    static func backup(_ store: Store) {
        save("Renewals backup \(store.today.iso).json", .json, try! Store.encoder.encode(store.library), store)
    }

    static func save(_ name: String, _ type: UTType, _ data: Data, _ store: Store) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = name
        panel.allowedContentTypes = [type]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try data.write(to: url, options: .atomic) } catch { store.alert = "Couldn’t save the file: \(error.localizedDescription)" }
    }

    // MARK: PDF

    private enum Row { case month(String, Double), charge(Charge) }

    static func pdf(_ store: Store, from: Day, through: Day) -> Data {
        let charges = store.ledger.charges(from: from, through: through)
        var rows: [Row] = []
        for (_, group) in Dictionary(grouping: charges, by: \.day.monthIndex).sorted(by: { $0.key < $1.key }) {
            rows.append(.month(group[0].day.monthTitle, group.total))
            rows += group.map { .charge($0) }
        }
        // The first page also carries the summary, so it holds fewer rows.
        let categories = Dictionary(grouping: charges) { store.library.category($0.sub.categoryID)?.name ?? "No category" }
            .map { ($0.key, $0.value.total) }.sorted { $0.1 > $1.1 }
        let perPage = 32
        let firstPage = max(4, perPage - 5 - (categories.count + 1) / 2)
        var pages = [Array(rows.prefix(firstPage))]
        var i = firstPage
        while i < rows.count {
            pages.append(Array(rows[i..<min(i + perPage, rows.count)]))
            i += perPage
        }

        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 595, height: 842)
        let ctx = CGContext(consumer: CGDataConsumer(data: data)!, mediaBox: &box, nil)!
        for (n, page) in pages.enumerated() {
            let view = VStack(alignment: .leading, spacing: 0) {
                if n == 0 {
                    Text("Subscription report").font(.system(size: 24, weight: .bold))
                    Text("\(from.full) – \(through.full)" + (store.library.list(store.listFilter).map { " · \($0.name)" } ?? ""))
                        .foregroundStyle(.secondary).padding(.top, 2)
                    Text(store.money(charges.total)).font(.system(size: 30, weight: .bold, design: .rounded)).padding(.top, 12)
                    Text("\(charges.count) payments").foregroundStyle(.secondary).padding(.bottom, 12)
                    LazyVGridStatic(items: categories.map { ($0.0, store.money($0.1)) }).padding(.bottom, 12)
                }
                ForEach(page.indices, id: \.self) { i in
                    switch page[i] {
                    case let .month(title, total):
                        HStack { Text(title); Spacer(); Text(store.money(total)) }
                            .font(.system(size: 12, weight: .bold)).frame(height: 22, alignment: .bottom)
                            .overlay(alignment: .bottom) { Rectangle().fill(.black.opacity(0.2)).frame(height: 0.5) }
                    case let .charge(c):
                        HStack {
                            Text(c.day.short).foregroundStyle(.secondary).frame(width: 60, alignment: .leading)
                            Text(c.sub.name).lineLimit(1)
                            Text(store.library.category(c.sub.categoryID)?.name ?? "").foregroundStyle(.secondary).lineLimit(1)
                            Spacer()
                            if c.sub.currency != store.library.currency { Text(store.money(c.amount, c.sub.currency)).foregroundStyle(.secondary) }
                            Text(store.money(c.converted)).frame(width: 90, alignment: .trailing)
                        }
                        .frame(height: 22)
                    }
                }
                Spacer(minLength: 0)
                HStack {
                    Text("Converted at rates from \(Day(Date(timeIntervalSince1970: store.rates.updated)).full)")
                    Spacer()
                    Text("Page \(n + 1) of \(pages.count)")
                }
                .font(.system(size: 9)).foregroundStyle(.secondary)
            }
            .font(.system(size: 11)).monospacedDigit()
            .padding(44)
            .frame(width: 595, height: 842)
            .background(.white)
            .environment(\.colorScheme, .light)
            ImageRenderer(content: view).render { _, draw in
                ctx.beginPDFPage(nil)
                draw(ctx)
                ctx.endPDFPage()
            }
        }
        ctx.closePDF()
        return data as Data
    }
}

/// Two plain columns; lazy grids don't draw in ImageRenderer.
private struct LazyVGridStatic: View {
    let items: [(String, String)]

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 28, verticalSpacing: 6) {
            ForEach(Array(stride(from: 0, to: items.count, by: 2)), id: \.self) { i in
                GridRow {
                    cell(items[i])
                    if i + 1 < items.count { cell(items[i + 1]) } else { Color.clear.frame(height: 1) }
                }
            }
        }
    }

    private func cell(_ item: (String, String)) -> some View {
        HStack { Text(item.0); Spacer(); Text(item.1).foregroundStyle(.secondary) }.frame(maxWidth: .infinity)
    }
}

struct ReportView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var from: Day
    @State private var through: Day

    init(year: Int) {
        _from = State(initialValue: Day(year, 1, 1))
        _through = State(initialValue: Day(year, 12, 31))
    }

    var body: some View {
        let charges = from <= through ? store.ledger.charges(from: from, through: through) : []
        VStack(alignment: .leading, spacing: 16) {
            Text("PDF report").font(.headline)
            Form {
                DatePicker("From", selection: $from.asDate, displayedComponents: .date)
                DatePicker("To", selection: $through.asDate, displayedComponents: .date)
            }
            HStack {
                Button("This month") { from = store.today.startOfMonth; through = store.today.endOfMonth }
                Button("This year") { from = Day(store.today.year, 1, 1); through = Day(store.today.year, 12, 31) }
                Button("Last 12 months") { from = store.today.adding(months: -12).adding(days: 1); through = store.today }
            }
            .controlSize(.small)
            Text("\(charges.count) payments, \(store.money(charges.total))").foregroundStyle(.secondary).monospacedDigit()
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save PDF…") {
                    Export.save("Subscriptions \(from.iso) to \(through.iso).pdf", .pdf, Export.pdf(store, from: from, through: through), store)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction).disabled(charges.isEmpty)
            }
        }
        .padding(20).frame(width: 380)
    }
}
