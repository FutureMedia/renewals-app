import Foundation
import Testing
@testable import Renewals

private let rates = RateTable(updated: 0, rates: ["USD": 1, "EUR": 0.8, "GBP": 0.5, "JPY": 150])

private func sub(_ name: String = "X", _ amount: Double = 10, _ currency: String = "USD", _ cycle: Cycle = .monthly,
                 _ start: Day, trial: Int = 0, end: Day? = nil) -> Subscription {
    Subscription(name: name, prices: [PricePoint(from: start, amount: amount)], currency: currency, cycle: cycle,
                 start: start, trialDays: trial, end: end)
}

private func sub(_ start: Day, trial: Int = 0, end: Day? = nil) -> Subscription {
    sub("X", 10, "USD", .monthly, start, trial: trial, end: end)
}

@Suite struct DayTests {
    @Test func matchesFoundation() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        for n in stride(from: -20_000, through: 40_000, by: 37) {
            let c = cal.dateComponents([.year, .month, .day, .weekday], from: Date(timeIntervalSince1970: Double(n) * 86_400))
            let d = Day(ordinal: n)
            #expect(d == Day(c.year!, c.month!, c.day!))
            #expect(d.ordinal == n)
            #expect(d.weekday == c.weekday!)
        }
    }

    @Test func codableAndValidation() throws {
        #expect(try JSONDecoder().decode([Day].self, from: Data(#"["2028-02-29"]"#.utf8)) == [Day(2028, 2, 29)])
        #expect(throws: (any Error).self) { try JSONDecoder().decode([Day].self, from: Data(#"["2027-02-29"]"#.utf8)) }
    }
}

@Suite struct BillingTests {
    @Test func monthEndDoesNotDrift() {
        let s = sub(.init(2027, 1, 31))
        #expect(s.charges(from: Day(2027, 1, 1), through: Day(2027, 5, 31))
            == [Day(2027, 1, 31), Day(2027, 2, 28), Day(2027, 3, 31), Day(2027, 4, 30), Day(2027, 5, 31)])
        // Starting the window later must give the same days.
        #expect(s.charges(from: Day(2027, 3, 1), through: Day(2027, 3, 31)) == [Day(2027, 3, 31)])
    }

    @Test func leapYearly() {
        let s = sub("X", 10, "USD", .yearly, Day(2028, 2, 29))
        #expect(s.charges(from: Day(2028, 1, 1), through: Day(2032, 12, 31)).map(\.iso)
            == ["2028-02-29", "2029-02-28", "2030-02-28", "2031-02-28", "2032-02-29"])
    }

    @Test func customAndWeekly() {
        #expect(sub("X", 1, "USD", Cycle(count: 2, unit: .week), Day(2026, 12, 25)).charges(from: Day(2027, 1, 1), through: Day(2027, 1, 31))
            == [Day(2027, 1, 8), Day(2027, 1, 22)])
        #expect(sub("X", 1, "USD", Cycle(count: 3, unit: .month), Day(2026, 11, 15)).nextCharge(onOrAfter: Day(2026, 11, 16)) == Day(2027, 2, 15))
        #expect(sub("X", 1, "USD", Cycle(count: 10, unit: .day), Day(2026, 1, 1)).nextCharge(onOrAfter: Day(2026, 1, 2)) == Day(2026, 1, 11))
    }

    /// Brute-force check that windowed queries never lose or invent a charge.
    @Test func windowsAgreeWithFullRun() {
        for cycle in [Cycle.weekly, .monthly, .yearly, Cycle(count: 5, unit: .month), Cycle(count: 9, unit: .day)] {
            let s = sub("X", 1, "USD", cycle, Day(2024, 10, 31))
            let all = s.charges(from: Day(2024, 1, 1), through: Day(2030, 12, 31))
            let pieces = (0..<84).flatMap { i -> [Day] in
                let m = Day(2024, 1, 1).adding(months: i)
                return s.charges(from: m, through: m.endOfMonth)
            }
            #expect(all == pieces)
            for o in stride(from: Day(2024, 1, 1).ordinal, to: Day(2029, 1, 1).ordinal, by: 11) {
                #expect(s.nextCharge(onOrAfter: Day(ordinal: o)) == all.first { $0.ordinal >= o })
            }
        }
    }

    @Test func trialDelaysFirstCharge() {
        var s = sub("X", 10, "USD", .monthly, Day(2027, 1, 1), trial: 14)
        #expect(s.charges(from: Day(2027, 1, 1), through: Day(2027, 2, 28)) == [Day(2027, 1, 15), Day(2027, 2, 15)])
        #expect(s.status(on: Day(2027, 1, 14)) == .trial)
        #expect(s.status(on: Day(2027, 1, 15)) == .active)
        s.cancel(today: Day(2027, 1, 5))
        #expect(s.charges(from: Day(2027, 1, 1), through: Day(2030, 1, 1)).isEmpty)
    }

    @Test func cancelKeepsPaidPeriod() {
        var s = sub(.init(2026, 1, 10))
        s.cancel(today: Day(2026, 3, 10))
        #expect(s.end == Day(2026, 4, 10))
        #expect(s.charges(from: Day(2026, 1, 1), through: Day(2027, 1, 1)).last == Day(2026, 3, 10))
        #expect(s.status(on: Day(2026, 4, 9)) == .cancelled)
        #expect(s.status(on: Day(2026, 4, 10)) == .ended)
    }

    @Test func oneTime() {
        let s = sub("X", 99, "USD", .once, Day(2026, 5, 5))
        #expect(s.charges(from: Day(2026, 1, 1), through: Day(2028, 1, 1)) == [Day(2026, 5, 5)])
        #expect(s.nextCharge(onOrAfter: Day(2026, 5, 6)) == nil)
    }
}

@Suite struct LedgerTests {
    @Test func priceHistoryAndConversion() {
        var s = sub("A", 8, "EUR", .monthly, Day(2026, 1, 5))
        s.prices.append(PricePoint(from: Day(2026, 7, 1), amount: 16))
        let ledger = Ledger(subs: [s, sub("B", 120, "USD", .yearly, Day(2025, 3, 1))], currency: "USD", rates: rates)
        let m = ledger.monthTotals(year: 2026)
        #expect(m[0] == 10)
        #expect(m[2] == 130)
        #expect(m[6] == 20)
        #expect(abs(m.total - (60 + 120 + 120)) < 1e-9)
        #expect(ledger.kind(ofMonth: Day(2026, 3, 1)) == .heavy)
        #expect(ledger.kind(ofMonth: Day(2026, 1, 1)) == .light)
        #expect(ledger.kind(ofMonth: Day(2024, 1, 1)) == nil)
    }
}

@Suite struct BillingChoiceTests {
    /// Each answer to "How is it billed?" must land in the right months and yearly total.
    @Test func choicesDriveTotals() {
        let cases: [(Cycle, [Int], [Int])] = [
            (.once, [2], []),
            (.monthly, Array(2...12), Array(1...12)),
            (.quarterly, [2, 5, 8, 11], [2, 5, 8, 11]),
            (.yearly, [2], [2]),
        ]
        for (cycle, first, second) in cases {
            let ledger = Ledger(subs: [sub("X", 30, "USD", cycle, Day(2027, 2, 10))], currency: "USD", rates: rates)
            for (year, months) in [(2027, first), (2028, second)] {
                let totals = ledger.monthTotals(year: year)
                #expect(totals.indices.filter { totals[$0] > 0 }.map { $0 + 1 } == months, "\(cycle.label) \(year)")
                #expect(totals.total == Double(30 * months.count))
            }
        }
    }

    @Test func unknownBillingIsAsked() {
        let importer = Importer(today: Day(2026, 12, 31), defaultCurrency: "USD", currencies: ["USD"], dayFirst: true)
        #expect(importer.parse("Netflix 15.99").map(\.cycle) == [nil])
        #expect(importer.parse("Name,Price,Billing\nA,5,Quarterly\nB,5,").map(\.cycle) == [.quarterly, nil])
    }

    @Test func monthIndexRoundTrip() {
        for i in 24_000..<24_030 { #expect(Day(monthIndex: i).monthIndex == i && Day(monthIndex: i).day == 1) }
    }
}

@Suite struct ImportTests {
    let importer = Importer(today: Day(2026, 12, 31), defaultCurrency: "USD", currencies: Set(rates.rates.keys), dayFirst: true)

    @Test func numbers() {
        let cases: [(String, Double)] = [("1,299.00", 1299), ("1.299,00", 1299), ("9,99", 9.99), ("15.9", 15.9), ("1,299", 1299),
                                         ("1.234.567", 1_234_567), ("20", 20), ("0.125", 0.125), ("1\u{00A0}299,50", 1299.5)]
        for (text, value) in cases { #expect(Importer.number(text) == value) }
    }

    @Test func csvRoundTrip() throws {
        var lib = Library.starter(currency: "USD")
        var s = sub("Tricky, \"Quoted\"", 9.99, "EUR", Cycle(count: 3, unit: .month), Day(2026, 2, 28), trial: 7, end: Day(2027, 2, 1))
        s.notes = "two\nlines"
        s.domain = "example.com"
        s.categoryID = lib.categories[1].id
        s.listID = lib.lists[1].id
        lib.subscriptions = [s, sub("One", 1299, "JPY", .once, Day(2026, 3, 4))]
        let out = importer.parse(Exporter.csv(lib))
        try #require(out.count == 2)
        #expect(out[0].name == s.name && out[0].amount == 9.99 && out[0].currency == "EUR" && out[0].cycle == s.cycle)
        #expect(out[0].start == s.start && out[0].trialDays == 7 && out[0].end == s.end && out[0].notes == s.notes)
        #expect(out[0].category == "Entertainment" && out[0].list == "Work" && out[0].domain == "example.com")
        #expect(out[1].cycle == .once && out[1].amount == 1299 && out[1].currency == "JPY")
    }

    @Test func notionAndSheetsHeaders() throws {
        let notion = importer.parse("Name,Monthly Cost,Billing Cycle,Next Billing Date,Tags\nFigma,€12.50,Annual,\"March 3, 2027\",Design\n,,,,\n")
        try #require(notion.count == 1)
        #expect(notion[0].amount == 12.5 && notion[0].currency == "EUR" && notion[0].cycle == .yearly)
        #expect(notion[0].start == Day(2027, 3, 3) && notion[0].category == "Design")
        let sheet = importer.parse("Service;Price;Renewal date;Payment method\nHetzner;4,51 €;05/04/2027;Visa")
        try #require(sheet.count == 1)
        #expect(sheet[0].amount == 4.51 && sheet[0].start == Day(2027, 4, 5) && sheet[0].payment == "Visa")
    }

    @Test func freeText() throws {
        let out = importer.parse("Netflix 15.99 EUR monthly 2027-01-12\n1Password - $35.88/yr, Feb 3\nMy shopping list\nMicrosoft 365: £59.99 per year")
        #expect(out.map(\.name) == ["Netflix", "1Password", "Microsoft 365"])
        #expect(out.map(\.amount) == [15.99, 35.88, 59.99])
        #expect(out.map(\.currency) == ["EUR", "USD", "GBP"])
        #expect(out.map(\.cycle) == [.monthly, .yearly, .yearly])
        #expect(out[0].start == Day(2027, 1, 12) && out[1].start == Day(2027, 2, 3))
    }

    @Test func appStoreLayouts() throws {
        let out = importer.parse("""
        9:41
        Subscriptions
        Active
        Apple Music
        Individual (1 month)
        Renews 24 January  $10.99
        iCloud+
        iCloud+ with 200 GB (Monthly)
        Renews March 3
        $2.99
        Bear Pro
        Annual plan
        Expires 5 Feb 2027  US$29.99
        """)
        #expect(out.map(\.name) == ["Apple Music", "iCloud+", "Bear Pro"])
        #expect(out.map(\.amount) == [10.99, 2.99, 29.99])
        #expect(out.map(\.cycle) == [.monthly, .monthly, .yearly])
        #expect(out.map(\.start) == [Day(2027, 1, 24), Day(2027, 3, 3), Day(2027, 2, 5)])
    }
}

@Suite struct ExportTests {
    @Test func rules() {
        #expect(Exporter.rule(sub(.init(2026, 1, 31), end: Day(2026, 6, 1)))
            == "FREQ=MONTHLY;INTERVAL=1;BYMONTHDAY=28,29,30,31;BYSETPOS=-1;UNTIL=20260531")
        #expect(Exporter.rule(sub("X", 1, "USD", .yearly, Day(2026, 5, 31))) == "FREQ=YEARLY;INTERVAL=1")
    }

    @Test func calendarLinesAreFolded() {
        var lib = Library.starter(currency: "USD")
        lib.subscriptions = [sub(String(repeating: "Long, name ", count: 20), 5, "USD", .monthly, Day(2026, 1, 1))]
        let ics = Exporter.ics(lib, today: Day(2026, 6, 1))
        #expect(ics.components(separatedBy: "\r\n").allSatisfy { $0.utf8.count <= 75 })
        #expect(ics.contains("TRIGGER:-PT15H"))
    }

    @Test func libraryRoundTrip() throws {
        var lib = Library.starter(currency: "EUR")
        lib.subscriptions = [sub(.init(2026, 1, 31), trial: 3)]
        #expect(try JSONDecoder().decode(Library.self, from: JSONEncoder().encode(lib)) == lib)
    }
}

@Suite struct CatalogTests {
    @Test func matching() {
        #expect(Catalog.services.count > 120)
        #expect(Set(Catalog.services.map(\.name)).count == Catalog.services.count)
        #expect(Catalog.match("Netflix Premium")?.name == "Netflix")
        #expect(Catalog.match("YouTube Music Family")?.name == "YouTube Music")
        #expect(Catalog.match("Bearings Weekly") == nil)
    }
}

@Suite struct UpdateTests {
    @Test func comparesVersionsNumerically() {
        #expect(Updates.isNewer("1.0.1", than: "1.0.0"))
        #expect(Updates.isNewer("1.10.0", than: "1.9.0"))
        #expect(!Updates.isNewer("1.0.0", than: "1.0.0"))
        #expect(!Updates.isNewer("1.9.0", than: "2.0.0"))
    }

    @Test func readsTheReleaseTag() throws {
        #expect(try Updates.version(from: Data(#"{"tag_name": "v1.2.0", "draft": false}"#.utf8)) == "1.2.0")
        #expect(throws: (any Error).self) { try Updates.version(from: Data(#"{"message": "Not Found"}"#.utf8)) }
    }
}
