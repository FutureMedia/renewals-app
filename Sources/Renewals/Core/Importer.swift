import Foundation

struct ImportCandidate: Identifiable, Equatable {
    var id = UUID()
    var name: String
    var amount: Double
    var currency: String
    /// nil when the source doesn’t say, so the user is asked.
    var cycle: Cycle?
    var start: Day
    var trialDays = 0
    var end: Day?
    var category = "", list = "", payment = "", domain = "", notes = ""
}

/// Reads subscriptions from spreadsheets (Google Sheets, Notion, our own CSV), free text,
/// and the text recognised in App Store subscription screenshots.
struct Importer {
    let today: Day
    let defaultCurrency: String
    let currencies: Set<String>
    /// 03/04 means 3 April when true, March 4 when false.
    var dayFirst = !(DateFormatter.dateFormat(fromTemplate: "Md", options: 0, locale: .current) ?? "").hasPrefix("M")

    func parse(_ text: String) -> [ImportCandidate] {
        let rows = Self.table(text)
        if let first = rows.first, let columns = columns(first) {
            return rows.dropFirst().compactMap { candidate($0, columns) }
        }
        let lines = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let store = parseStore(lines)
        return store.isEmpty ? lines.compactMap(parseLine) : store
    }

    // MARK: Tables

    static func table(_ text: String) -> [[String]] {
        let text = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\u{FEFF}", with: "")
        let head = text.prefix { $0 != "\n" }
        let delimiter = ["\t", ";", ","].max { a, b in
            head.filter { $0 == a }.count < head.filter { $0 == b }.count
        }! as Character
        var rows: [[String]] = [], row: [String] = [], field = "", quoted = false
        var i = text.startIndex
        while i < text.endIndex {
            let c = text[i]
            let next = text.index(after: i)
            if quoted {
                if c == "\"" {
                    if next < text.endIndex, text[next] == "\"" {
                        field.append("\"")
                        i = text.index(after: next)
                        continue
                    }
                    quoted = false
                } else { field.append(c) }
            } else if c == "\"", field.isEmpty { quoted = true
            } else if c == delimiter { row.append(field); field = ""
            } else if c == "\n" { row.append(field); rows.append(row); row = []; field = ""
            } else { field.append(c) }
            i = next
        }
        row.append(field)
        rows.append(row)
        return rows.map { $0.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) } }.filter { $0.contains { !$0.isEmpty } }
    }

    private enum Column: CaseIterable {
        case name, amount, currency, cycle, start, trial, end, category, list, payment, domain, notes

        /// Most specific first within a column; columns are matched in declaration order of `match`.
        var keys: [String] {
            switch self {
            case .name: ["name", "service", "subscription", "title", "app", "product"]
            case .amount: ["amount", "price", "cost", "fee"]
            case .currency: ["currency"]
            case .cycle: ["cycle", "frequency", "period", "billing", "interval", "recurrence", "plan", "type"]
            case .start: ["start", "next", "renew", "due", "date", "first"]
            case .trial: ["trial"]
            case .end: ["ends", "end", "expires", "expiry", "cancel"]
            case .category: ["category", "tag"]
            case .list: ["list", "group"]
            case .payment: ["payment method", "paid with", "card", "account", "payment"]
            case .domain: ["website", "url", "link", "domain"]
            case .notes: ["note", "comment", "description"]
            }
        }
    }

    private func columns(_ header: [String]) -> [Column: Int]? {
        let titles = header.map { $0.lowercased() }
        var result: [Column: Int] = [:]
        // Exact titles win over partial ones, and each column is used once.
        for exact in [true, false] {
            for column in Column.allCases where result[column] == nil {
                search: for key in column.keys {
                    for (i, title) in titles.enumerated() where !result.values.contains(i) {
                        let words = title.split { !$0.isLetter }.map(String.init)
                        if exact ? title == key : words.contains(where: { $0.hasPrefix(key) }) || (key.contains(" ") && title.contains(key)) {
                            // "Next payment" and "Billing date" are dates, whatever else they mention.
                            let isDate = words.contains(where: { w in ["date", "next", "renew", "due"].contains(where: w.hasPrefix) })
                            if isDate, column != .start, column != .end { continue }
                            result[column] = i
                            break search
                        }
                    }
                }
            }
        }
        return result[.name] != nil && result[.amount] != nil ? result : nil
    }

    private func candidate(_ row: [String], _ columns: [Column: Int]) -> ImportCandidate? {
        func value(_ c: Column) -> String {
            guard let i = columns[c], i < row.count else { return "" }
            return row[i]
        }
        guard !value(.name).isEmpty, let money = money(value(.amount)) else { return nil }
        let code = value(.currency).uppercased()
        return ImportCandidate(
            name: value(.name), amount: money.amount,
            currency: currencies.contains(code) ? code : symbol(value(.currency)) ?? money.currency ?? defaultCurrency,
            cycle: cycle(value(.cycle)),
            start: date(value(.start)) ?? today,
            trialDays: max(0, Int(value(.trial)) ?? 0),
            end: date(value(.end)),
            category: value(.category), list: value(.list), payment: value(.payment),
            domain: value(.domain), notes: value(.notes)
        )
    }

    // MARK: Free text — "Netflix 15.99 EUR monthly 2026-01-12"

    func parseLine(_ line: String) -> ImportCandidate? {
        let day = dateMatch(line)
        let rest = day.map { line.replacingCharacters(in: $0.range, with: " ") } ?? line
        guard let money = money(rest), let range = money.range else { return nil }
        let separators = CharacterSet(charactersIn: " \t-–—:|,•*·")
        let name = String(rest[..<range.lowerBound]).trimmingCharacters(in: separators)
        guard name.contains(where: \.isLetter) else { return nil }
        return ImportCandidate(name: name, amount: money.amount, currency: money.currency ?? defaultCurrency,
                               cycle: cycle(rest), start: day?.day ?? today)
    }

    // MARK: App Store screenshots — name, plan, "Renews 24 March", price

    func parseStore(_ lines: [String]) -> [ImportCandidate] {
        var result: [ImportCandidate] = [], block: [String] = []
        let renewal = /(?i)\b(renews|expires|next billing|billed|starts)\b/
        var i = 0
        while i < lines.count {
            let line = lines[i]
            i += 1
            block.append(line)
            guard line.contains(renewal), let day = dateMatch(line) else { continue }
            // The price sits on its own row under the date in some layouts.
            if i < lines.count, let next = money(lines[i]), !block.contains(where: { priced($0) != nil }),
               lines[i].filter(\.isLetter).count <= 3, next.range != nil {
                block.append(lines[i])
                i += 1
            }
            defer { block = [] }
            let headings = /(?i)^(subscriptions?|active|inactive|expired|sort.*|done|edit|back|manage.*|\d{1,2}:\d{2}.*)$/
            let body = block.filter { !$0.contains(headings) }
            guard let price = block.lazy.compactMap({ priced($0) }).first, let title = body.first, title != line else { continue }
            let name = title.replacing(/\s{2,}.*$/, with: "").trimmingCharacters(in: .whitespaces)
            result.append(ImportCandidate(
                name: name, amount: price.amount, currency: price.currency ?? defaultCurrency,
                cycle: body.dropFirst().lazy.compactMap { cycle($0) }.first, start: day.day
            ))
        }
        return result
    }

    /// An amount that carries a currency, so "1 month" or "24 March" is never read as a price.
    private func priced(_ s: String) -> Money? { money(s).flatMap { $0.currency == nil ? nil : $0 } }

    // MARK: Values

    struct Money { var amount: Double; var currency: String?; var range: Range<String.Index>? }

    private static let symbols: [(String, String)] = [
        ("US$", "USD"), ("CA$", "CAD"), ("A$", "AUD"), ("NZ$", "NZD"), ("HK$", "HKD"), ("R$", "BRL"), ("$", "USD"),
        ("€", "EUR"), ("£", "GBP"), ("¥", "JPY"), ("₴", "UAH"), ("₹", "INR"), ("₩", "KRW"), ("₺", "TRY"), ("₽", "RUB"),
        ("₪", "ILS"), ("₫", "VND"), ("₱", "PHP"), ("฿", "THB"), ("₦", "NGN"), ("zł", "PLN"), ("Kč", "CZK"),
    ]

    private func symbol(_ s: String) -> String? {
        guard let hit = Self.symbols.first(where: { s.contains($0.0) }) else { return nil }
        // A bare "$" means the user's own dollar if they have one.
        if hit.0 == "$", ["CAD", "AUD", "NZD", "MXN", "SGD", "HKD"].contains(defaultCurrency) { return defaultCurrency }
        return hit.1
    }

    /// Prefers a number next to a currency, then one with decimals, then the first number.
    func money(_ s: String) -> Money? {
        let number = /\d[\d.,'\u{00A0}\u{202F}]*/
        let signs = #"(?:US\$|CA\$|A\$|NZ\$|HK\$|R\$|[$€£¥₴₹₩₺₽₪₫₱฿₦]|zł|Kč|\b[A-Za-z]{3}\b)"#
        let before = try! Regex<Substring>("\(signs)\\s?$"), after = try! Regex<Substring>("^\\s?\(signs)")
        var best: (score: Int, money: Money)?
        for m in s.matches(of: number) {
            guard let amount = Self.number(String(m.output)) else { continue }
            var range = m.range, code: String?
            func read(_ hit: Substring) -> String? {
                let t = hit.trimmingCharacters(in: .whitespaces)
                return currencies.contains(t.uppercased()) ? t.uppercased() : symbol(t)
            }
            if let hit = s[..<range.lowerBound].firstMatch(of: before), let c = read(hit.output) {
                code = c
                range = hit.range.lowerBound..<range.upperBound
            } else if let hit = s[range.upperBound...].firstMatch(of: after), let c = read(hit.output) {
                code = c
                range = range.lowerBound..<hit.range.upperBound
            }
            let score = code != nil ? 2 : m.output.contains(/[.,]\d{1,2}$/) ? 1 : 0
            if best == nil || score > best!.score { best = (score, Money(amount: amount, currency: code, range: range)) }
        }
        return best?.money
    }

    /// Handles 1,299.00 / 1.299,00 / 1 299,00 / 9,99.
    static func number(_ raw: String) -> Double? {
        var s = raw.filter { $0.isNumber || $0 == "." || $0 == "," }
        while let last = s.last, !last.isNumber { s.removeLast() }
        if let i = s.lastIndex(where: { $0 == "." || $0 == "," }) {
            let decimals = s.distance(from: i, to: s.endIndex) - 1
            let repeated = s.filter { $0 == s[i] }.count > 1
            let whole = s[..<i].filter(\.isNumber), fraction = s[s.index(after: i)...]
            s = (decimals == 3 && !whole.isEmpty && whole != "0") || repeated ? whole + fraction : "\(whole).\(fraction)"
        }
        return Double(s)
    }

    func cycle(_ s: String) -> Cycle? {
        let s = s.lowercased()
        if s.contains(/one[- ]?time|once|lifetime/) { return .once }
        if s.contains(/quarter/) { return .quarterly }
        if s.contains(/semi-?annual|half[- ]year/) { return Cycle(count: 6, unit: .month) }
        if s.contains(/bi-?weekly|fortnight/) { return Cycle(count: 2, unit: .week) }
        if let m = s.firstMatch(of: /(\d+)[ -]?(day|week|month|year|mo|yr)/), let n = Int(m.1), n > 0, n <= 1000 {
            let unit: Cycle.Unit = switch m.2 {
            case "day": .day
            case "week": .week
            case "year", "yr": .year
            default: .month
            }
            return Cycle(count: n, unit: unit)
        }
        if s.contains(/year|annual|\/\s?yr?\b/) { return .yearly }
        if s.contains(/month|\/\s?mo?\b/) { return .monthly }
        if s.contains(/week|\/\s?wk?\b/) { return .weekly }
        if s.contains(/daily|per day/) { return Cycle(count: 1, unit: .day) }
        return nil
    }

    func date(_ s: String) -> Day? { dateMatch(s)?.day }

    func dateMatch(_ s: String) -> (day: Day, range: Range<String.Index>)? {
        if let m = s.firstMatch(of: /(\d{4})[-\/.](\d{1,2})[-\/.](\d{1,2})/), let d = Day(validating: Int(m.1)!, Int(m.2)!, Int(m.3)!) {
            return (d, m.range)
        }
        if let m = s.firstMatch(of: /\b(\d{1,2})[-\/.](\d{1,2})[-\/.](\d{4}|\d{2})\b/) {
            let a = Int(m.1)!, b = Int(m.2)!, y = Int(m.3)! + (m.3.count == 2 ? 2000 : 0)
            let order = dayFirst ? [(b, a), (a, b)] : [(a, b), (b, a)]
            if let d = order.lazy.compactMap({ Day(validating: y, $0.0, $0.1) }).first { return (d, m.range) }
        }
        let months = "(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\\.?"
        let monthFirst = try! Regex<(Substring, Substring, Substring, Substring?)>("(?i)\\b\(months)\\s+(\\d{1,2})(?:st|nd|rd|th)?\\b(?:,?\\s+(\\d{4}))?")
        let dateFirst = try! Regex<(Substring, Substring, Substring, Substring?)>("(?i)\\b(\\d{1,2})(?:st|nd|rd|th)?\\s+\(months)(?:,?\\s+(\\d{4}))?")
        if let m = s.firstMatch(of: dateFirst), let d = named(m.output.2, m.output.1, m.output.3) { return (d, m.range) }
        if let m = s.firstMatch(of: monthFirst), let d = named(m.output.1, m.output.2, m.output.3) { return (d, m.range) }
        return nil
    }

    /// Without a year, a date means its next occurrence.
    private func named(_ month: Substring, _ day: Substring, _ year: Substring?) -> Day? {
        let names = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
        guard let m = names.firstIndex(of: month.prefix(3).lowercased()), let d = Int(day) else { return nil }
        if let year { return Day(validating: Int(year)!, m + 1, d) }
        return (today.year...today.year + 4).lazy.compactMap { Day(validating: $0, m + 1, d) }.first { $0 >= today }
    }
}
