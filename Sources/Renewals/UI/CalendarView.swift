import SwiftUI

extension Day {
    var monthTitle: String { date().formatted(.dateTime.month(.wide).year()) }
    var short: String { date().formatted(.dateTime.day().month(.abbreviated)) }
    var full: String { date().formatted(date: .long, time: .omitted) }

    func relative(to today: Day) -> String {
        switch ordinal - today.ordinal {
        case 0: "Today"
        case 1: "Tomorrow"
        case let n where n > 1 && n <= 30: "In \(n) days"
        default: date().formatted(date: .abbreviated, time: .omitted)
        }
    }
}

struct CalendarView: View {
    @Environment(Store.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var month: Day?
    @State private var showRemaining = false

    private var shown: Day { month ?? store.today.startOfMonth }

    var body: some View {
        let ledger = store.ledger
        let charges = ledger.charges(from: shown, through: shown.endOfMonth)
        VStack(spacing: 20) {
            header(ledger, charges)
            pager(ledger)
        }
        .padding(.vertical, 24)
        .background {
            // Invisible buttons give the arrow keys somewhere to land.
            Group {
                Button("") { step(-1) }.keyboardShortcut(.leftArrow, modifiers: .command)
                Button("") { step(1) }.keyboardShortcut(.rightArrow, modifiers: .command)
                Button("") { goToToday() }.keyboardShortcut("t")
            }
            .opacity(0)
            .accessibilityHidden(true)
        }
        .overlay(alignment: .bottom) {
            if store.library.subscriptions.isEmpty {
                EmptyLibraryView().frame(maxHeight: 220).background(.regularMaterial, in: .rect(cornerRadius: 20))
                    .frame(maxWidth: 480).padding(.bottom, 80)
            }
        }
    }

    /// Neighbouring months sit side by side and slide past; two each way keeps fast clicking free of gaps.
    private func pager(_ ledger: Ledger) -> some View {
        GeometryReader { geo in
            ZStack {
                ForEach(shown.monthIndex - 2...shown.monthIndex + 2, id: \.self) { index in
                    let page = Day(monthIndex: index)
                    let charges = ledger.charges(from: page, through: page.endOfMonth)
                    HStack(alignment: .top, spacing: 24) {
                        MonthGrid(month: page, charges: Dictionary(grouping: charges, by: \.day))
                        PaymentList(month: page, charges: charges).frame(width: 250)
                    }
                    .padding(.horizontal, 24)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .offset(x: CGFloat(index - shown.monthIndex) * geo.size.width)
                    .allowsHitTesting(page == shown)
                    .accessibilityHidden(page != shown)
                    .transition(.identity)
                }
            }
        }
        .clipped()
    }

    private func slide(to target: Day) {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.35)) { month = target }
    }

    private func step(_ n: Int) { slide(to: shown.adding(months: n)) }

    private func goToToday() {
        let target = store.today.startOfMonth
        let distance = target.monthIndex - shown.monthIndex
        guard distance != 0 else { return }
        if abs(distance) > 1 {
            // From further away, land next door first so it is still a single slide.
            month = target.adding(months: -distance.signum())
            DispatchQueue.main.async { slide(to: target) }
        } else {
            slide(to: target)
        }
    }

    @ViewBuilder private func header(_ ledger: Ledger, _ charges: [Charge]) -> some View {
        let isCurrent = shown == store.today.startOfMonth
        let remaining = charges.filter { $0.day >= store.today }.total
        let total = charges.total
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                Button { step(-1) } label: { Image(systemName: "chevron.left") }.help("Previous month (⌘←)").accessibilityLabel("Previous month")
                Text(shown.monthTitle).font(.title3).foregroundStyle(.secondary).frame(minWidth: 170)
                    .contentTransition(.opacity)
                Button { step(1) } label: { Image(systemName: "chevron.right") }.help("Next month (⌘→)").accessibilityLabel("Next month")
            }
            .buttonStyle(.borderless)

            Button { showRemaining.toggle() } label: {
                Text(store.money(isCurrent && showRemaining ? remaining : total))
                    .font(.system(size: 46, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(.snappy(duration: 0.2), value: showRemaining)
            }
            .buttonStyle(.plain)
            .allowsHitTesting(isCurrent)
            .help(isCurrent ? "Switch between the month’s total and what is still to pay" : "")

            HStack(spacing: 8) {
                if isCurrent, showRemaining {
                    Text("Still to pay this month").foregroundStyle(.secondary)
                } else if let kind = ledger.kind(ofMonth: shown) {
                    KindBadge(kind: kind)
                } else {
                    Text("Nothing due").foregroundStyle(.secondary)
                }
                if !isCurrent { Button("Today") { goToToday() }.controlSize(.small).help("Back to this month (⌘T)") }
            }
            .frame(height: 24)

            if let budget = store.budget { BudgetBar(spent: total, budget: budget) }
        }
    }
}

private struct KindBadge: View {
    let kind: Ledger.MonthKind

    var body: some View {
        let (icon, color): (String, Color) = switch kind {
        case .light: ("arrow.down", .blue)
        case .regular: ("equal", .green)
        case .heavy: ("arrow.up", .orange)
        }
        Label(kind.rawValue, systemImage: icon)
            .font(.callout.weight(.medium))
            .padding(.horizontal, 12).padding(.vertical, 4)
            .background(color.opacity(0.18), in: .capsule)
            .help("Compared with this year’s average month")
    }
}

private struct BudgetBar: View {
    @Environment(Store.self) private var store
    let spent: Double, budget: Double

    var body: some View {
        let over = spent > budget
        VStack(spacing: 4) {
            ProgressView(value: min(spent, budget), total: budget).tint(over ? .red : .accentColor)
            Text(over ? "\(store.money(spent - budget)) over the \(store.money(budget)) budget"
                      : "\(store.money(budget - spent)) left of \(store.money(budget))")
                .font(.caption).foregroundStyle(.secondary)
        }
        .frame(width: 260)
    }
}

/// The month's payments: what is still to come first, then what has been paid.
private struct PaymentList: View {
    @Environment(Store.self) private var store
    let month: Day
    let charges: [Charge]

    var body: some View {
        let upcoming = charges.filter { $0.day >= store.today }
        let paid = charges.filter { $0.day < store.today }
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                if month.endOfMonth >= store.today {
                    title("Upcoming", upcoming)
                    if upcoming.isEmpty { Text("Nothing left to pay in \(month.monthTitle)").font(.callout).foregroundStyle(.secondary) }
                    ForEach(upcoming) { row($0) }
                }
                if !paid.isEmpty {
                    title("Paid", paid).padding(.top, upcoming.isEmpty && month.endOfMonth < store.today ? 0 : 14)
                    ForEach(paid) { row($0).opacity(0.65) }
                } else if month.endOfMonth < store.today {
                    Text("Nothing was paid in \(month.monthTitle)").font(.callout).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.never)
    }

    private func title(_ text: String, _ items: [Charge]) -> some View {
        HStack {
            Text(text).font(.headline)
            Spacer()
            if !items.isEmpty { Text(store.money(items.total)).foregroundStyle(.secondary).monospacedDigit() }
        }
    }

    private func row(_ c: Charge) -> some View {
        Button { store.editing = c.sub } label: {
            HStack(spacing: 10) {
                SubIconView(sub: c.sub, size: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text(c.sub.name).lineLimit(1)
                    Text("\(c.day == store.today ? "Today" : c.day.short) · \(c.endsTrial ? "Trial ends" : c.sub.cycle.label)")
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 4)
                Text(store.money(c.amount, c.sub.currency)).monospacedDigit().lineLimit(1).fixedSize()
            }
            .padding(.vertical, 5)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help("Edit \(c.sub.name)")
    }
}

struct MonthGrid: View {
    @Environment(Store.self) private var store
    let month: Day
    let charges: [Day: [Charge]]
    var compact = false

    var body: some View {
        let first = Calendar.current.firstWeekday
        let lead = (month.weekday - first + 7) % 7
        let count = month.endOfMonth.day
        let rows = (lead + count + 6) / 7
        let gap: CGFloat = compact ? 3 : 7
        let symbols = Calendar.current.veryShortStandaloneWeekdaySymbols
        VStack(spacing: gap) {
            HStack(spacing: gap) {
                ForEach(0..<7, id: \.self) { i in
                    Text(symbols[(i + first - 1) % 7]).font(compact ? .caption2 : .caption.weight(.semibold))
                        .foregroundStyle(.secondary).frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)
            ForEach(0..<rows, id: \.self) { row in
                HStack(spacing: gap) {
                    ForEach(0..<7, id: \.self) { col in
                        let n = row * 7 + col - lead + 1
                        if (1...count).contains(n) {
                            let day = Day(month.year, month.month, n)
                            if compact { CompactCell(day: day, charges: charges[day] ?? []) } else { DayCell(day: day, charges: charges[day] ?? []) }
                        } else {
                            Color.clear.frame(maxWidth: .infinity, maxHeight: compact ? 26 : .infinity)
                        }
                    }
                }
            }
        }
    }
}

private struct CompactCell: View {
    @Environment(Store.self) private var store
    let day: Day
    let charges: [Charge]

    var body: some View {
        let tint = charges.first.map { Color(hex: $0.sub.colorHex) }
        Text("\(day.day)")
            .font(.caption.weight(charges.isEmpty ? .regular : .semibold)).monospacedDigit()
            .foregroundStyle(charges.isEmpty ? .secondary : .primary)
            .frame(maxWidth: .infinity, minHeight: 26)
            .background(tint?.opacity(0.35) ?? .primary.opacity(0.04), in: .rect(cornerRadius: 6))
            .overlay { if day == store.today { RoundedRectangle(cornerRadius: 6).strokeBorder(.primary.opacity(0.6), lineWidth: 1.5) } }
            .help(charges.map(\.sub.name).joined(separator: ", "))
    }
}

private struct DayCell: View {
    @Environment(Store.self) private var store
    let day: Day
    let charges: [Charge]
    @State private var open = false
    @State private var hover = false

    /// The one thing about this day worth calling out.
    private var note: (String, String)? {
        if charges.contains(where: \.endsTrial) { return ("Trial ends", "hourglass") }
        if charges.contains(where: { $0.sub.cycle.unit == .once }) { return ("One-time", "1.circle") }
        if charges.contains(where: { $0.sub.cycle.isLong }) { return ("Yearly", "star.fill") }
        if charges.contains(where: { $0.sub.cycle == .quarterly }) { return ("Quarterly", "square.grid.2x2.fill") }
        return nil
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let isToday = day == store.today
        Button { open = true } label: {
            ZStack {
                shape.fill(fill)
                HStack(spacing: -10) {
                    ForEach(charges.prefix(3)) { SubIconView(sub: $0.sub, size: 32) }
                    if charges.count > 3 {
                        Text("+\(charges.count - 3)").font(.caption.weight(.semibold)).padding(.leading, 14)
                    }
                }
                .opacity(day < store.today ? 0.6 : 1)
            }
            .overlay(alignment: .bottomTrailing) {
                Text("\(day.day)").font(.caption.weight(isToday ? .bold : .medium)).monospacedDigit()
                    .foregroundStyle(isToday ? .primary : .secondary).padding(7)
            }
            .overlay(alignment: .topLeading) {
                if let note {
                    Label(note.0, systemImage: note.1).font(.system(size: 9.5, weight: .semibold)).labelStyle(TightLabel()).padding(6)
                }
            }
            .overlay { shape.strokeBorder(.primary.opacity(isToday ? 0.7 : hover ? 0.2 : 0), lineWidth: isToday ? 2 : 1) }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, minHeight: 58, maxHeight: .infinity)
        .onHover { hover = $0 }
        .help(charges.map { "\($0.sub.name) · \(store.money($0.amount, $0.sub.currency))" }.joined(separator: "\n"))
        .popover(isPresented: $open, arrowEdge: .bottom) { DayPopover(day: day, charges: charges) { open = false } }
        .accessibilityLabel(day.full)
        .accessibilityValue(charges.isEmpty ? "Nothing due" : charges.map { "\($0.sub.name), \(store.money($0.amount, $0.sub.currency))" }.joined(separator: "; "))
    }

    private var fill: AnyShapeStyle {
        guard let first = charges.first else { return AnyShapeStyle(.primary.opacity(hover ? 0.08 : 0.045)) }
        return AnyShapeStyle(Color(hex: first.sub.colorHex).opacity(day < store.today ? 0.16 : 0.3))
    }
}

private struct TightLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) { configuration.icon.imageScale(.small); configuration.title }.lineLimit(1)
    }
}

private struct DayPopover: View {
    @Environment(Store.self) private var store
    let day: Day
    let charges: [Charge]
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(day.full).font(.headline)
                Spacer(minLength: 24)
                if charges.count > 1 { Text(store.money(charges.total)).foregroundStyle(.secondary).monospacedDigit() }
            }
            ForEach(charges) { c in
                Button {
                    close()
                    store.editing = c.sub
                } label: {
                    HStack(spacing: 10) {
                        SubIconView(sub: c.sub, size: 30)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(c.sub.name).fontWeight(.medium)
                            Text(c.endsTrial ? "Trial ends, then \(c.sub.cycle.label.lowercased())" : c.sub.cycle.label)
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 24)
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(store.money(c.amount, c.sub.currency)).monospacedDigit()
                            if c.sub.currency != store.library.currency {
                                Text("≈ \(store.money(c.converted))").font(.caption).foregroundStyle(.secondary).monospacedDigit()
                            }
                        }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .help("Edit \(c.sub.name)")
            }
            if charges.isEmpty { Text("Nothing due").foregroundStyle(.secondary) }
            Divider()
            Button {
                close()
                store.adding = .init(day: day)
            } label: { Label("Add subscription on this day", systemImage: "plus") }
                .buttonStyle(.borderless)
        }
        .padding(16)
        .frame(minWidth: 290)
    }
}
