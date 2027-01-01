import SwiftUI

struct StatsView: View {
    enum Mode: String, CaseIterable, Identifiable {
        case year = "By month", category = "By category", payment = "By payment method"
        var id: Self { self }
    }

    struct Slice: Identifiable { let id: String; let name: String; let amount: Double; let color: Color }

    @Environment(Store.self) private var store
    @AppStorage("statsMode") private var mode = Mode.year
    @State private var pickedYear: Int?
    @State private var focusMonth: Int?
    @State private var focusSlice: String?
    @State private var reporting = false

    private var year: Int { pickedYear ?? store.today.year }

    var body: some View {
        if store.library.subscriptions.isEmpty {
            EmptyLibraryView()
        } else {
            content
        }
    }

    private var content: some View {
        let ledger = store.ledger
        let charges = ledger.charges(year: year)
        let months = ledger.monthTotals(year: year)
        let previous = ledger.monthTotals(year: year - 1).total
        let active = store.filtered.filter { [.active, .trial].contains($0.status(on: store.today)) }.count
        return VStack(spacing: 20) {
            HStack {
                Picker("Year", selection: Binding(get: { year }, set: { pickedYear = $0 })) {
                    ForEach(years, id: \.self) { Text(String($0)).tag($0) }
                }
                .labelsHidden().fixedSize()
                Picker("Breakdown", selection: $mode) { ForEach(Mode.allCases) { Text($0.rawValue).tag($0) } }.labelsHidden().fixedSize()
                Spacer()
                Text("\(active) active \(active == 1 ? "subscription" : "subscriptions")").foregroundStyle(.secondary)
                Button("PDF Report…") { reporting = true }
            }
            if charges.isEmpty {
                ContentUnavailableView("No payments in \(String(year))", systemImage: "chart.pie")
            } else {
                HStack(alignment: .center, spacing: 32) {
                    if mode == .year {
                        RadialYear(year: year, totals: months, charges: charges, focus: $focusMonth).frame(maxWidth: 440)
                        monthTable(months)
                    } else {
                        let slices = slices(charges)
                        Donut(slices: slices, focus: $focusSlice).frame(maxWidth: 400)
                        sliceTable(slices, total: charges.total)
                    }
                }
                .frame(maxHeight: .infinity)
            }
            tiles(months, previous: previous)
        }
        .padding(24)
        .sheet(isPresented: $reporting) { ReportView(year: year) }
    }

    private var years: [Int] {
        let first = store.library.subscriptions.map(\.firstCharge.year).min() ?? store.today.year
        return Array(min(first, store.today.year)...store.today.year + 1).reversed()
    }

    // MARK: Side tables

    private func monthTable(_ totals: [Double]) -> some View {
        VStack(spacing: 0) {
            ForEach(0..<12, id: \.self) { m in
                HStack {
                    Text(Day(year, m + 1, 1).date().formatted(.dateTime.month(.wide)))
                        .fontWeight(year == store.today.year && m + 1 == store.today.month ? .bold : .regular)
                    Spacer()
                    Text(store.money(totals[m])).monospacedDigit().foregroundStyle(totals[m] == 0 ? .secondary : .primary)
                }
                .padding(.vertical, 5).padding(.horizontal, 10)
                .background(.primary.opacity(focusMonth == m ? 0.08 : 0), in: .rect(cornerRadius: 6))
                .contentShape(.rect)
                .onHover { focusMonth = $0 ? m : nil }
            }
        }
        .frame(width: 260)
    }

    private func sliceTable(_ slices: [Slice], total: Double) -> some View {
        VStack(spacing: 0) {
            ForEach(slices) { s in
                HStack(spacing: 8) {
                    Circle().fill(s.color).frame(width: 10, height: 10)
                    Text(s.name).lineLimit(1)
                    Spacer()
                    Text(store.money(s.amount)).monospacedDigit()
                    Text((s.amount / total).formatted(.percent.precision(.fractionLength(0)))).monospacedDigit()
                        .foregroundStyle(.secondary).frame(width: 42, alignment: .trailing)
                }
                .padding(.vertical, 7).padding(.horizontal, 10)
                .background(.primary.opacity(focusSlice == s.id ? 0.08 : 0), in: .rect(cornerRadius: 6))
                .contentShape(.rect)
                .onHover { focusSlice = $0 ? s.id : nil }
            }
        }
        .frame(width: 320)
    }

    /// At most seven named slices; the rest fold into one so every colour stays distinguishable.
    private func slices(_ charges: [Charge]) -> [Slice] {
        let lib = store.library
        let groups = Dictionary(grouping: charges) { mode == .category ? $0.sub.categoryID : $0.sub.paymentID }
        var all = groups.filter { $0.value.total > 0 }.map { id, charges -> Slice in
            if mode == .category {
                let c = lib.category(id)
                return Slice(id: c?.id.uuidString ?? "none", name: c?.name ?? "No category", amount: charges.total, color: .chart(c?.slot))
            }
            let i = lib.payments.firstIndex { $0.id == id }
            return Slice(id: i.map { lib.payments[$0].id.uuidString } ?? "none", name: i.map { lib.payments[$0].name } ?? "No payment method",
                         amount: charges.total, color: .chart(i))
        }
        .sorted { ($1.amount, $0.name) < ($0.amount, $1.name) }
        if all.count > 8 {
            let rest = all[7...].reduce(0) { $0 + $1.amount }
            all = Array(all[..<7]) + [Slice(id: "rest", name: "Everything else", amount: rest, color: .gray)]
        }
        return all
    }

    // MARK: Tiles

    private func tiles(_ months: [Double], previous: Double) -> some View {
        let total = months.total
        let peak = months.indices.max { months[$0] < months[$1] }!
        let change = previous > 0 ? (total - previous) / previous : nil
        return HStack(spacing: 14) {
            Tile(title: year < store.today.year ? "Spent in \(String(year))" : "\(String(year)) forecast", value: store.money(total),
                 detail: change.map { "\($0.formatted(.percent.precision(.fractionLength(0)).sign(strategy: .always()))) vs \(String(year - 1))" })
            Tile(title: "Average month", value: store.money(total / 12), detail: nil)
            Tile(title: "Peak month", value: total > 0 ? Day(year, peak + 1, 1).date().formatted(.dateTime.month(.wide)) : "—",
                 detail: total > 0 ? store.money(months[peak]) : nil)
        }
    }
}

private struct Tile: View {
    let title: String, value: String, detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.callout).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline) {
                Text(value).font(.system(.title2, design: .rounded).weight(.bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 4)
                if let detail { Text(detail).font(.caption).foregroundStyle(.secondary).monospacedDigit().lineLimit(1) }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.primary.opacity(0.05), in: .rect(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }
}

/// Twelve spokes, January at the top; distance from the centre is that month's total.
private struct RadialYear: View {
    @Environment(Store.self) private var store
    let year: Int
    let totals: [Double]
    let charges: [Charge]
    @Binding var focus: Int?

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let radius = side / 2 - 24
            let top = max(totals.max() ?? 0, 0.01)
            let points = totals.map { radius * $0 / top }
            let now = year == store.today.year ? store.today.month - 1 : nil
            ZStack {
                ForEach(1..<4) { i in
                    Circle().stroke(.primary.opacity(0.1)).frame(width: radius * 2 * Double(i) / 3).position(center)
                }
                Path { p in
                    for m in 0..<12 { p.move(to: center); p.addLine(to: at(m, radius, center)) }
                }
                .stroke(.primary.opacity(0.08))
                blob(points, center).fill(Color.chart(0).opacity(0.22))
                blob(points, center).stroke(Color.chart(0), lineWidth: 2)
                ForEach(0..<12, id: \.self) { m in
                    let on = focus == m
                    Circle().fill(m == now || on ? Color.chart(0) : Color(nsColor: .windowBackgroundColor))
                        .overlay(Circle().stroke(Color.chart(0), lineWidth: 2))
                        .frame(width: on ? 13 : 9, height: on ? 13 : 9)
                        .position(at(m, points[m], center))
                    Text(Day(year, m + 1, 1).date().formatted(.dateTime.month(.abbreviated)))
                        .font(.caption.weight(m == now ? .bold : .regular)).foregroundStyle(m == now || on ? .primary : .secondary)
                        .position(at(m, radius + 14, center))
                }
                if let m = focus {
                    tooltip(m)
                        .position(x: center.x, y: center.y)
                        .allowsHitTesting(false)
                }
            }
            .contentShape(.rect)
            .onContinuousHover { phase in
                guard case let .active(p) = phase, hypot(p.x - center.x, p.y - center.y) > 12 else { focus = nil; return }
                let turn = atan2(p.x - center.x, center.y - p.y) / (2 * .pi) * 12
                focus = (Int(turn.rounded()) + 12) % 12
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityLabel("Spending by month, listed alongside")
    }

    private func at(_ m: Int, _ r: Double, _ c: CGPoint) -> CGPoint {
        let a = Double(m) / 12 * 2 * .pi
        return CGPoint(x: c.x + r * sin(a), y: c.y - r * cos(a))
    }

    /// Handles run along the circle at each point, so the curve never bulges past a real value.
    private func blob(_ r: [Double], _ c: CGPoint) -> Path {
        let k = 4.0 / 3 * tan(.pi / 24)
        func handle(_ m: Int, _ dir: Double) -> CGPoint {
            let a = Double(m) / 12 * 2 * .pi, p = at(m, r[m], c)
            return CGPoint(x: p.x + dir * k * r[m] * cos(a), y: p.y + dir * k * r[m] * sin(a))
        }
        return Path { p in
            p.move(to: at(0, r[0], c))
            for m in 0..<12 {
                let n = (m + 1) % 12
                p.addCurve(to: at(n, r[n], c), control1: handle(m, 1), control2: handle(n, -1))
            }
            p.closeSubpath()
        }
    }

    private func tooltip(_ m: Int) -> some View {
        let items = charges.filter { $0.day.month == m + 1 }.sorted { $0.converted > $1.converted }
        return VStack(alignment: .leading, spacing: 6) {
            Text(Day(year, m + 1, 1).date().formatted(.dateTime.month(.wide))).font(.callout).foregroundStyle(.secondary)
            Text(store.money(totals[m])).font(.title3.weight(.bold)).monospacedDigit()
            ForEach(items.prefix(3)) { c in
                HStack(spacing: 6) {
                    SubIconView(sub: c.sub, size: 18)
                    Text(c.sub.name).lineLimit(1)
                    Spacer(minLength: 12)
                    Text(store.money(c.converted)).foregroundStyle(.secondary).monospacedDigit()
                }
                .font(.caption)
            }
            if items.count > 3 { Text("and \(items.count - 3) more").font(.caption).foregroundStyle(.secondary) }
        }
        .padding(12)
        .frame(width: 210, alignment: .leading)
        .background(.regularMaterial, in: .rect(cornerRadius: 12))
        .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
    }
}

private struct Donut: View {
    @Environment(Store.self) private var store
    let slices: [StatsView.Slice]
    @Binding var focus: String?

    var body: some View {
        let total = slices.reduce(0) { $0 + $1.amount }
        let starts = slices.indices.map { i in slices[..<i].reduce(0) { $0 + $1.amount } / total }
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height), line = side * 0.085
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let gap = slices.count > 1 ? 3 / (.pi * (side - line)) : 0
            ZStack {
                ForEach(Array(slices.enumerated()), id: \.element.id) { i, s in
                    Circle()
                        .trim(from: starts[i] + gap / 2, to: max(starts[i] + s.amount / total - gap / 2, starts[i] + gap / 2 + 0.001))
                        .stroke(s.color.opacity(focus == nil || focus == s.id ? 1 : 0.3), style: StrokeStyle(lineWidth: line))
                        .rotationEffect(.degrees(-90))
                        .frame(width: side - line, height: side - line)
                }
                if let s = slices.first(where: { $0.id == focus }) ?? slices.first {
                    VStack(spacing: 4) {
                        Text(s.name).font(.title3.weight(.semibold)).multilineTextAlignment(.center)
                        Text("\(store.money(s.amount)) · \((s.amount / total).formatted(.percent.precision(.fractionLength(0))))")
                            .foregroundStyle(.secondary).monospacedDigit()
                    }
                    .frame(width: side * 0.62)
                }
            }
            .position(center)
            .contentShape(.rect)
            .onContinuousHover { phase in
                guard case let .active(p) = phase else { focus = nil; return }
                let d = hypot(p.x - center.x, p.y - center.y)
                guard d < side / 2 + 8, d > side / 2 - line - 14 else { focus = nil; return }
                var turn = atan2(p.x - center.x, center.y - p.y) / (2 * .pi)
                if turn < 0 { turn += 1 }
                focus = slices.indices.last { starts[$0] <= turn }.map { slices[$0].id }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityLabel("Share of spending, listed alongside")
    }
}
