import Foundation

struct Cycle: Codable, Hashable {
    enum Unit: String, Codable, CaseIterable { case once, day, week, month, year }
    var count: Int
    var unit: Unit

    static let once = Cycle(count: 1, unit: .once)
    static let weekly = Cycle(count: 1, unit: .week)
    static let monthly = Cycle(count: 1, unit: .month)
    static let quarterly = Cycle(count: 3, unit: .month)
    static let yearly = Cycle(count: 1, unit: .year)
    static let presets: [Cycle] = [.weekly, .monthly, .quarterly, .yearly, .once]

    var label: String {
        switch (count, unit) {
        case (_, .once): "One-time"
        case (1, .day): "Daily"
        case (1, .week): "Weekly"
        case (1, .month): "Monthly"
        case (3, .month): "Quarterly"
        case (1, .year): "Yearly"
        default: "Every \(count) \(unit.rawValue)s"
        }
    }

    /// For cycles of a year or longer, which deserve a heads-up on the calendar.
    var isLong: Bool { unit == .year || (unit == .month && count >= 12) }
}

struct PricePoint: Codable, Hashable, Identifiable {
    var id = UUID()
    var from: Day
    var amount: Double
}

struct SubIcon: Codable, Hashable {
    enum Kind: String, Codable { case logo, emoji, symbol, image }
    var kind: Kind = .logo
    /// Emoji, SF Symbol name, or file name inside the library's Icons folder.
    var value = ""
}

struct Subscription: Codable, Hashable, Identifiable {
    var id = UUID()
    var name = ""
    /// Sorted by date; the first entry also covers everything before it.
    var prices: [PricePoint]
    var currency: String
    var cycle = Cycle.monthly
    var start: Day
    /// Days after `start` before the first charge.
    var trialDays = 0
    /// Nothing is charged on or after this day.
    var end: Day?
    var categoryID: UUID?
    var listID: UUID?
    var paymentID: UUID?
    var colorHex = "8E8E93"
    var icon = SubIcon()
    var domain = ""
    var notes = ""
    /// nil = library default, -1 = off, otherwise days before the charge.
    var reminderDays: Int?
}

struct SubList: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var budget: Double?
}

struct SubCategory: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    /// Index into the chart palette; nil draws in neutral grey.
    var slot: Int?
}

struct PaymentMethod: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
}

struct Library: Codable, Equatable {
    var subscriptions: [Subscription] = []
    var lists: [SubList]
    var categories: [SubCategory]
    var payments: [PaymentMethod]
    var currency: String
    /// Monthly budget across all lists.
    var budget: Double?
    var reminderDays = 1
    var reminderHour = 9

    static func starter(currency: String) -> Library {
        Library(
            lists: ["Personal", "Work"].map { SubList(name: $0) },
            categories: Catalog.categories.enumerated().map { SubCategory(name: $1, slot: $0) },
            payments: ["Credit card", "PayPal", "Apple Account", "Bank transfer"].map { PaymentMethod(name: $0) },
            currency: currency
        )
    }

    func category(_ id: UUID?) -> SubCategory? { categories.first { $0.id == id } }
    func list(_ id: UUID?) -> SubList? { lists.first { $0.id == id } }
    func payment(_ id: UUID?) -> PaymentMethod? { payments.first { $0.id == id } }
}

struct RateTable: Codable {
    /// Unix time the provider published the table.
    var updated: Double
    /// Units of each currency per US dollar.
    var rates: [String: Double]

    func convert(_ amount: Double, from: String, to: String) -> Double {
        from == to ? amount : amount / (rates[from] ?? 1) * (rates[to] ?? 1)
    }
}
