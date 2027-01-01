import SwiftUI
import UniformTypeIdentifiers

/// First step of adding: pick a known service or type any name.
struct AddView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let day: Day
    @State private var query = ""
    @State private var draft: Subscription?
    @FocusState private var focused: Bool

    var body: some View {
        if let draft {
            EditorView(sub: draft, isNew: true)
        } else {
            picker
        }
    }

    private var picker: some View {
        let name = query.trimmingCharacters(in: .whitespaces)
        let hits = Catalog.search(query)
        return VStack(spacing: 0) {
            HStack {
                TextField("Service name", text: $query, prompt: Text("Search or type a name"))
                    .textFieldStyle(.roundedBorder).controlSize(.large).focused($focused)
                    .onSubmit { if !name.isEmpty { choose(name, hits.first { $0.name.caseInsensitiveCompare(name) == .orderedSame } ?? Catalog.match(name)) } }
                Button("Import…") {
                    dismiss()
                    store.importing = true
                }
                .controlSize(.large)
            }
            .padding(20)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if name.isEmpty { Text("Popular").font(.headline) }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
                        ForEach(hits) { service in
                            Button { choose(service.name, service) } label: { tile(service) }.buttonStyle(.plain)
                        }
                    }
                    if !name.isEmpty, !hits.contains(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
                        Button { choose(name, Catalog.match(name)) } label: { Label("Add “\(name)”", systemImage: "plus").padding(.vertical, 4) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20).padding(.bottom, 20)
            }
            Divider()
            HStack {
                Text("Starting \(day.full)").foregroundStyle(.secondary)
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
            }
            .padding(16)
        }
        .frame(width: 600, height: 540)
        .onAppear { focused = true }
    }

    private func choose(_ name: String, _ service: Service?) {
        draft = store.newSubscription(name: name, service: service, day: day)
    }

    private func tile(_ service: Service) -> some View {
        VStack(spacing: 8) {
            SubIconView(sub: store.newSubscription(name: service.name, service: service, day: day), size: 36)
            Text(service.name).font(.callout).lineLimit(1).truncationMode(.tail)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 12).padding(.horizontal, 6)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 12))
        .contentShape(.rect)
    }
}

/// Text-backed so the value is always current, even if Save is clicked while the field has focus.
struct AmountField: View {
    let title: String
    @Binding var value: Double
    @State private var text: String

    init(_ title: String, value: Binding<Double>) {
        self.title = title
        _value = value
        let v = value.wrappedValue
        _text = State(initialValue: v == 0 ? "" : v.formatted(.number.grouping(.never).precision(.fractionLength(0...6))))
    }

    var body: some View {
        TextField(title, text: $text, prompt: Text("0"))
            .monospacedDigit().multilineTextAlignment(.trailing)
            .onChange(of: text) { value = Importer.number(text) ?? 0 }
    }
}

extension Binding where Value == Day {
    var asDate: Binding<Date> { Binding<Date>(get: { wrappedValue.date() }, set: { wrappedValue = Day($0) }) }
}

struct CurrencyPicker: View {
    @Environment(Store.self) private var store
    let title: String
    @Binding var code: String

    var body: some View {
        let used = Set(store.library.subscriptions.map(\.currency) + [store.library.currency, "USD", "EUR", "GBP"])
        Picker(title, selection: $code) {
            ForEach(used.sorted(), id: \.self) { Text(label($0)).tag($0) }
            Divider()
            ForEach(store.rates.rates.keys.filter { !used.contains($0) }.sorted(), id: \.self) { Text(label($0)).tag($0) }
        }
    }

    private func label(_ c: String) -> String {
        Locale.current.localizedString(forCurrencyCode: c).map { "\(c) – \($0)" } ?? c
    }
}

struct EditorView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var sub: Subscription
    let isNew: Bool
    @State private var customCycle = false
    @State private var customTrial = false
    /// New subscriptions can't be added until the user says how they are billed.
    @State private var billingChosen = false
    @State private var deleting: Subscription?
    @FocusState private var amountFocused: Bool

    private static let trials = [0, 7, 14, 30, 90]
    private static let symbols = ["star.fill", "heart.fill", "bolt.fill", "house.fill", "car.fill", "wifi", "phone.fill", "tv.fill",
                                  "music.note", "gamecontroller.fill", "book.fill", "newspaper.fill", "graduationcap.fill", "dumbbell.fill",
                                  "cross.case.fill", "pawprint.fill", "fork.knife", "cup.and.saucer.fill", "airplane", "shield.fill",
                                  "cloud.fill", "server.rack", "globe", "creditcard.fill"]

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                SubIconView(sub: sub, size: 48)
                TextField("Name", text: $sub.name, prompt: Text("Name")).textFieldStyle(.plain).font(.title2.weight(.semibold))
            }
            .padding(.horizontal, 24).padding(.top, 22).padding(.bottom, 6)
            Form {
                if isNew { billingQuestion }
                price
                schedule
                details
                appearance
                if !isNew { history }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                if !isNew {
                    Button("Delete…", role: .destructive) { deleting = sub }
                    Button(sub.end == nil ? "Mark as Cancelled" : "Mark as Active") {
                        if sub.end == nil { sub.cancel(today: store.today) } else { sub.end = nil }
                    }
                }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(isNew ? "Add" : "Save") { save() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(sub.name.trimmingCharacters(in: .whitespaces).isEmpty || (isNew && !billingChosen))
                    .help(isNew && !billingChosen ? "Choose how it is billed first" : "")
            }
            .padding(16)
        }
        .frame(width: 540, height: 660)
        .onAppear {
            customCycle = !Cycle.presets.contains(sub.cycle)
            customTrial = !Self.trials.contains(sub.trialDays)
        }
        .confirmDelete($deleting) {
            store.delete($0)
            dismiss()
        }
    }

    private func save() {
        sub.name = sub.name.trimmingCharacters(in: .whitespaces)
        if sub.prices.count == 1 { sub.prices[0].from = sub.start }
        sub.prices.sort { $0.from < $1.from }
        store.upsert(sub)
        dismiss()
    }

    // MARK: Sections

    private var billingQuestion: some View {
        SwiftUI.Section("How is it billed?") {
            HStack(spacing: 8) {
                ForEach([Cycle.once, .monthly, .quarterly, .yearly], id: \.self) { cycle in
                    choice(cycle.label, on: billingChosen && !customCycle && sub.cycle == cycle) {
                        customCycle = false
                        sub.cycle = cycle
                    }
                }
                choice("Other", on: billingChosen && customCycle) {
                    customCycle = true
                    sub.cycle = .weekly
                }
            }
            if customCycle { customCycleRow }
        }
    }

    private func choice(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button {
            action()
            // A one-time purchase has neither.
            if sub.cycle.unit == .once { sub.trialDays = 0; sub.end = nil; customTrial = false }
            billingChosen = true
            amountFocused = true
        } label: {
            Text(title).fontWeight(on ? .semibold : .regular).lineLimit(1)
                .frame(maxWidth: .infinity).padding(.vertical, 9)
                .background(on ? Color.accentColor.opacity(0.25) : .primary.opacity(0.06), in: .rect(cornerRadius: 8))
                .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(on ? Color.accentColor : .clear, lineWidth: 1.5) }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var customCycleRow: some View {
        LabeledContent("Every") {
            HStack {
                Stepper(value: $sub.cycle.count, in: 1...1000) { Text("\(sub.cycle.count)").monospacedDigit() }
                Picker("Unit", selection: $sub.cycle.unit) {
                    ForEach([Cycle.Unit.day, .week, .month, .year], id: \.self) { Text(sub.cycle.count == 1 ? $0.rawValue : $0.rawValue + "s").tag($0) }
                }
                .labelsHidden().fixedSize()
            }
        }
    }

    private var amountTitle: String {
        guard !isNew || billingChosen else { return "Amount" }
        return switch sub.cycle {
        case .once: "Price"
        case .weekly: "Amount per week"
        case .monthly: "Amount per month"
        case .quarterly: "Amount per quarter"
        case .yearly: "Amount per year"
        default: "Amount per payment"
        }
    }

    @ViewBuilder private var price: some View {
        SwiftUI.Section {
            if sub.prices.count == 1 {
                AmountField(amountTitle, value: $sub.prices[0].amount).focused($amountFocused)
            } else {
                ForEach($sub.prices) { $point in
                    HStack {
                        if point.id == sub.prices.first?.id {
                            Text("Original price")
                        } else {
                            Text("From")
                            DatePicker("From", selection: $point.from.asDate, displayedComponents: .date).labelsHidden().fixedSize()
                        }
                        Spacer()
                        AmountField("Amount", value: $point.amount).labelsHidden().frame(width: 100)
                        Button { sub.prices.removeAll { $0.id == point.id } } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.borderless).help("Remove this price").accessibilityLabel("Remove this price")
                    }
                }
            }
            CurrencyPicker(title: "Currency", code: $sub.currency)
            if !isNew {
                Button("Add Price Change") {
                    if sub.prices.count == 1 { sub.prices[0].from = sub.start }
                    let day = sub.nextCharge(onOrAfter: store.today) ?? store.today
                    sub.prices.append(PricePoint(from: day, amount: sub.price))
                }
                .help("Keeps past payments at the old price")
            }
        }
    }

    @ViewBuilder private var schedule: some View {
        SwiftUI.Section {
            if !isNew {
                Picker("Billed", selection: Binding(
                    get: { customCycle ? nil : Optional(sub.cycle) },
                    set: { if let c = $0 { sub.cycle = c; customCycle = false } else { customCycle = true; if sub.cycle.unit == .once { sub.cycle = .monthly } } }
                )) {
                    ForEach(Cycle.presets, id: \.self) { Text($0.label).tag(Optional($0)) }
                    Divider()
                    Text("Custom").tag(Cycle?.none)
                }
                if customCycle { customCycleRow }
            }
            DatePicker(sub.cycle.unit == .once ? "Date" : "Started", selection: $sub.start.asDate, displayedComponents: .date)
            if sub.cycle.unit != .once {
                Picker("Free trial", selection: Binding(
                    get: { customTrial ? -1 : sub.trialDays },
                    set: { if $0 == -1 { customTrial = true } else { customTrial = false; sub.trialDays = $0 } }
                )) {
                    Text("None").tag(0)
                    ForEach(Self.trials.dropFirst(), id: \.self) { Text("\($0) days").tag($0) }
                    Divider()
                    Text("Custom").tag(-1)
                }
                if customTrial {
                    Stepper(value: $sub.trialDays, in: 0...730) { Text("Trial length: \(sub.trialDays) days").monospacedDigit() }
                }
                Toggle("Has an end date", isOn: Binding(
                    get: { sub.end != nil },
                    set: { sub.end = $0 ? (sub.nextCharge(onOrAfter: store.today.adding(days: 1)) ?? store.today) : nil }
                ))
                if let end = sub.end {
                    DatePicker("Ends", selection: Binding(get: { end.date() }, set: { sub.end = Day($0) }), displayedComponents: .date)
                }
            }
            Picker("Remind me", selection: $sub.reminderDays) {
                Text("Default (\(Self.reminder(store.library.reminderDays).lowercased()))").tag(Int?.none)
                Divider()
                ForEach(Self.reminderOptions, id: \.self) { Text(Self.reminder($0)).tag(Optional($0)) }
            }
        } footer: {
            if let next = sub.nextCharge(onOrAfter: store.today) {
                let year = sub.cycle.unit == .once ? 0 : store.yearly(sub)
                Text("Next payment \(next.full)" + (year > 0 ? ". \(store.money(year)) over the next 12 months." : "")).foregroundStyle(.secondary)
            } else {
                Text("No further payments. Nothing is charged on or after the end date.").foregroundStyle(.secondary)
            }
        }
    }

    static let reminderOptions = [-1, 0, 1, 2, 3, 7, 14, 30]
    static func reminder(_ days: Int) -> String {
        switch days {
        case -1: "Never"
        case 0: "On the day"
        case 1: "1 day before"
        default: "\(days) days before"
        }
    }

    @ViewBuilder private var details: some View {
        SwiftUI.Section {
            Picker("List", selection: $sub.listID) {
                Text("None").tag(UUID?.none)
                ForEach(store.library.lists) { Text($0.name).tag(Optional($0.id)) }
            }
            Picker("Category", selection: $sub.categoryID) {
                Text("None").tag(UUID?.none)
                ForEach(store.library.categories) { Text($0.name).tag(Optional($0.id)) }
            }
            Picker("Paid with", selection: $sub.paymentID) {
                Text("None").tag(UUID?.none)
                ForEach(store.library.payments) { Text($0.name).tag(Optional($0.id)) }
            }
            TextField("Website", text: $sub.domain, prompt: Text("example.com"))
            TextField("Notes", text: $sub.notes, axis: .vertical).lineLimit(1...5)
        }
    }

    @ViewBuilder private var appearance: some View {
        SwiftUI.Section {
            Picker("Icon", selection: Binding(get: { sub.icon.kind }, set: setIcon)) {
                Text("Logo").tag(SubIcon.Kind.logo)
                Text("Emoji").tag(SubIcon.Kind.emoji)
                Text("Symbol").tag(SubIcon.Kind.symbol)
                Text("Image…").tag(SubIcon.Kind.image)
            }
            .pickerStyle(.segmented)
            if sub.icon.kind == .emoji {
                TextField("Emoji", text: Binding(get: { sub.icon.value }, set: { sub.icon.value = $0.last.map(String.init) ?? "" }))
            }
            if sub.icon.kind == .symbol {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 8), spacing: 8) {
                    ForEach(Self.symbols, id: \.self) { name in
                        Button { sub.icon.value = name } label: {
                            Image(systemName: name).frame(width: 32, height: 28)
                                .background(sub.icon.value == name ? Color.accentColor.opacity(0.3) : .clear, in: .rect(cornerRadius: 6))
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            ColorPicker("Color", selection: Binding(get: { Color(hex: sub.colorHex) }, set: { sub.colorHex = $0.hex }), supportsOpacity: false)
        }
    }

    private func setIcon(_ kind: SubIcon.Kind) {
        switch kind {
        case .logo: sub.icon = SubIcon()
        case .emoji: sub.icon = SubIcon(kind: .emoji, value: "⭐️")
        case .symbol: sub.icon = SubIcon(kind: .symbol, value: Self.symbols[0])
        case .image:
            let panel = NSOpenPanel()
            panel.allowedContentTypes = [.image]
            if panel.runModal() == .OK, let url = panel.url, let name = store.importIcon(url) { sub.icon = SubIcon(kind: .image, value: name) }
        }
    }

    private var history: some View {
        let paid = Ledger(subs: [sub], currency: sub.currency, rates: store.rates).charges(from: sub.start, through: store.today)
        return SwiftUI.Section {
            LabeledContent("Paid so far") {
                Text("\(store.money(paid.reduce(0) { $0 + $1.amount }, sub.currency)) in \(paid.count) \(paid.count == 1 ? "payment" : "payments")").monospacedDigit()
            }
        }
    }
}
