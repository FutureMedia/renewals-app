import AppKit
import Observation
import SwiftUI

/// Owns the library and keeps it on disk. Everything the views show derives from here.
@MainActor @Observable
final class Store {
    var library: Library { didSet { if library != oldValue { save() } } }
    private(set) var rates: RateTable
    private(set) var today = Day.today
    private(set) var folder: URL
    private(set) var ratesError: String?
    var alert: String?

    // Shared UI state
    var listFilter: UUID?
    var editing: Subscription?
    var adding: AddRequest?
    var importing = false

    struct AddRequest: Identifiable { let id = UUID(); var day: Day }

    @ObservationIgnored private var diskDate: Date?
    @ObservationIgnored private var loading = false
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private let reminders = Reminders()
    let updates = Updates()

    static let isolated = ProcessInfo.processInfo.environment["RENEWALS_DATA_DIR"].map { URL(fileURLWithPath: $0) }
    static let defaultFolder = isolated ?? URL.applicationSupportDirectory.appending(path: "Renewals")

    init() {
        let bundled = try! JSONDecoder().decode(RateTable.self, from: Data(contentsOf: Bundle.main.url(forResource: "rates", withExtension: "json")!))
        rates = (try? JSONDecoder().decode(RateTable.self, from: Data(contentsOf: Self.ratesCache))) ?? bundled
        let saved = Self.isolated == nil ? UserDefaults.standard.string(forKey: "dataFolder") : nil
        folder = saved.map { URL(fileURLWithPath: $0) } ?? Self.defaultFolder
        let local = Locale.current.currency?.identifier ?? "USD"
        library = .starter(currency: bundled.rates[local] == nil ? "USD" : local)
        load()

        NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        // Picks up edits another Mac synced into a shared folder while this app sits in the menu bar.
        timer = .scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.reloadIfChanged() }
        }
        refresh()
    }

    func refresh() {
        today = .today
        reloadIfChanged()
        reminders.schedule(library, today: today)
        Task { await updateRates() }
        Task { await updates.checkDaily() }
    }

    // MARK: Derived

    var filtered: [Subscription] {
        guard let listFilter else { return library.subscriptions }
        return library.subscriptions.filter { $0.listID == listFilter }
    }

    var ledger: Ledger { Ledger(subs: filtered, currency: library.currency, rates: rates) }
    var budget: Double? { listFilter == nil ? library.budget : library.list(listFilter)?.budget }

    func money(_ value: Double, _ code: String? = nil) -> String { value.formatted(.currency(code: code ?? library.currency)) }

    func rounded(_ value: Double) -> String {
        value.formatted(.currency(code: library.currency).precision(.fractionLength(0)))
    }

    // MARK: Changes

    func upsert(_ sub: Subscription) {
        if let i = library.subscriptions.firstIndex(where: { $0.id == sub.id }) {
            library.subscriptions[i] = sub
        } else {
            library.subscriptions.append(sub)
        }
    }

    func delete(_ sub: Subscription) { library.subscriptions.removeAll { $0.id == sub.id } }

    func toggleCancelled(_ sub: Subscription) {
        var s = sub
        if s.end == nil { s.cancel(today: today) } else { s.end = nil }
        upsert(s)
    }

    func newSubscription(name: String, service: Service?, day: Day) -> Subscription {
        var s = Subscription(name: name, prices: [PricePoint(from: day, amount: 0)], currency: library.currency, start: day)
        s.listID = listFilter ?? library.lists.first?.id
        if let service { apply(service, to: &s) }
        return s
    }

    func apply(_ service: Service, to s: inout Subscription) {
        s.domain = service.domain
        s.colorHex = service.colorHex
        if let match = library.categories.first(where: { $0.name == service.category }) { s.categoryID = match.id }
    }

    /// Adds imported rows, creating any categories, lists and payment methods they mention.
    func add(_ candidates: [ImportCandidate]) {
        var lib = library
        for c in candidates {
            var s = Subscription(name: c.name, prices: [PricePoint(from: c.start, amount: c.amount)], currency: c.currency,
                                 cycle: c.cycle ?? .monthly, start: c.start, trialDays: c.trialDays, end: c.end, notes: c.notes)
            s.listID = listFilter ?? lib.lists.first?.id
            if let service = Catalog.match(c.name) { apply(service, to: &s) }
            if !c.domain.isEmpty { s.domain = c.domain }
            if !c.category.isEmpty {
                if !lib.categories.contains(where: { $0.name.caseInsensitiveCompare(c.category) == .orderedSame }) {
                    lib.categories.append(SubCategory(name: c.category))
                }
                s.categoryID = lib.categories.first { $0.name.caseInsensitiveCompare(c.category) == .orderedSame }?.id
            }
            if !c.list.isEmpty {
                if !lib.lists.contains(where: { $0.name.caseInsensitiveCompare(c.list) == .orderedSame }) {
                    lib.lists.append(SubList(name: c.list))
                }
                s.listID = lib.lists.first { $0.name.caseInsensitiveCompare(c.list) == .orderedSame }?.id
            }
            if !c.payment.isEmpty {
                if !lib.payments.contains(where: { $0.name.caseInsensitiveCompare(c.payment) == .orderedSame }) {
                    lib.payments.append(PaymentMethod(name: c.payment))
                }
                s.paymentID = lib.payments.first { $0.name.caseInsensitiveCompare(c.payment) == .orderedSame }?.id
            }
            lib.subscriptions.append(s)
        }
        library = lib
    }

    var importer: Importer {
        Importer(today: today, defaultCurrency: library.currency, currencies: Set(rates.rates.keys))
    }

    // MARK: Disk

    private var file: URL { folder.appending(path: "library.json") }
    var iconFolder: URL { folder.appending(path: "Icons") }

    private func modified() -> Date? {
        try? FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date
    }

    private func load() {
        guard let data = try? Data(contentsOf: file) else { return }
        diskDate = modified()
        do {
            let lib = try JSONDecoder().decode(Library.self, from: data)
            loading = true
            library = lib
            loading = false
        } catch {
            let copy = setAside()
            save()
            alert = "Your library file couldn’t be read, so it was moved to “\(copy)” in the data folder. Nothing was deleted."
        }
    }

    private func reloadIfChanged() {
        if let date = modified(), date != diskDate { load() }
    }

    /// Renames the file on disk so it is never overwritten.
    private func setAside() -> String {
        let stamp = Date().formatted(.verbatim("\(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits) \(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)).\(minute: .twoDigits).\(second: .twoDigits)", timeZone: .current, calendar: Day.gregorian))
        let name = "library (kept \(stamp)).json"
        try? FileManager.default.moveItem(at: file, to: folder.appending(path: name))
        return name
    }

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }()

    private func save() {
        guard !loading else { return }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if let date = modified(), date != diskDate {
                alert = "Another Mac changed this library at the same time. Its version was kept as “\(setAside())” in the data folder."
            }
            try Self.encoder.encode(library).write(to: file, options: .atomic)
            diskDate = modified()
        } catch {
            alert = "Your changes couldn’t be saved: \(error.localizedDescription)"
        }
        reminders.schedule(library, today: today)
    }

    /// Uses the library already in `new` if there is one, otherwise copies the current one there.
    func move(to new: URL) {
        let old = iconFolder
        let exists = FileManager.default.fileExists(atPath: new.appending(path: "library.json").path)
        folder = new
        diskDate = nil
        if new == Self.defaultFolder {
            UserDefaults.standard.removeObject(forKey: "dataFolder")
        } else {
            UserDefaults.standard.set(new.path, forKey: "dataFolder")
        }
        if exists {
            load()
            alert = "Opened the library that was already in “\(new.lastPathComponent)”. Your previous one is still in its old folder."
        } else {
            save()
            try? FileManager.default.copyItem(at: old, to: iconFolder)
        }
    }

    func importIcon(_ url: URL) -> String? {
        guard let image = NSImage(contentsOf: url), let png = image.png(side: 256) else { return nil }
        let name = UUID().uuidString + ".png"
        try? FileManager.default.createDirectory(at: iconFolder, withIntermediateDirectories: true)
        return (try? png.write(to: iconFolder.appending(path: name))) == nil ? nil : name
    }

    // MARK: Exchange rates

    private static let ratesCache = (isolated ?? URL.cachesDirectory.appending(path: "Renewals")).appending(path: "rates.json")

    func updateRates(force: Bool = false) async {
        guard force || Date().timeIntervalSince1970 - rates.updated > 86_400 else { return }
        struct Response: Decodable { let time_last_update_unix: Double; let rates: [String: Double] }
        do {
            let (data, _) = try await URLSession.shared.data(from: URL(string: "https://open.er-api.com/v6/latest/USD")!)
            let r = try JSONDecoder().decode(Response.self, from: data)
            // Merging keeps a currency usable if the provider ever drops it.
            rates = RateTable(updated: r.time_last_update_unix, rates: rates.rates.merging(r.rates) { $1 })
            ratesError = nil
            try? FileManager.default.createDirectory(at: Self.ratesCache.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? JSONEncoder().encode(rates).write(to: Self.ratesCache, options: .atomic)
        } catch {
            ratesError = "Couldn’t update rates. Using the last known ones."
        }
    }
}

extension NSImage {
    func png(side: CGFloat) -> Data? {
        guard size.width > 0, size.height > 0,
              let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(side), pixelsHigh: Int(side), bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        let scale = max(side / size.width, side / size.height)
        let w = size.width * scale, h = size.height * scale
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        draw(in: NSRect(x: (side - w) / 2, y: (side - h) / 2, width: w, height: h))
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])
    }
}
