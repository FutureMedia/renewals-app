import Foundation

/// A calendar date without a time or time zone, so a renewal on the 3rd stays on the 3rd wherever the Mac is.
struct Day: Hashable, Comparable {
    let year: Int, month: Int, day: Int

    init(_ year: Int, _ month: Int, _ day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    static func < (a: Day, b: Day) -> Bool {
        (a.year, a.month, a.day) < (b.year, b.month, b.day)
    }

    static func daysIn(month: Int, year: Int) -> Int {
        switch month {
        case 2: (year % 4 == 0 && year % 100 != 0) || year % 400 == 0 ? 29 : 28
        case 4, 6, 9, 11: 30
        default: 31
        }
    }

    // MARK: Arithmetic (proleptic Gregorian, days since 1970-01-01)

    var ordinal: Int {
        let y = month <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let doy = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + day - 1
        return era * 146_097 + yoe * 365 + yoe / 4 - yoe / 100 + doy - 719_468
    }

    init(ordinal: Int) {
        let z = ordinal + 719_468
        let era = (z >= 0 ? z : z - 146_096) / 146_097
        let doe = z - era * 146_097
        let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let m = mp + (mp < 10 ? 3 : -9)
        self.init(yoe + era * 400 + (m <= 2 ? 1 : 0), m, doy - (153 * mp + 2) / 5 + 1)
    }

    /// Months since year 0; `init(monthIndex:)` gives back the first of that month.
    var monthIndex: Int { year * 12 + month - 1 }

    init(monthIndex: Int) { self.init(monthIndex / 12, monthIndex % 12 + 1, 1) }

    /// 1 = Sunday … 7 = Saturday, matching `Calendar.firstWeekday`.
    var weekday: Int { ((ordinal + 4) % 7 + 7) % 7 + 1 }

    func adding(days: Int) -> Day { Day(ordinal: ordinal + days) }

    /// Clamps to the end of shorter months (31 Jan + 1 month = 28/29 Feb).
    func adding(months: Int) -> Day {
        let index = monthIndex + months
        let y = index / 12, m = index % 12 + 1
        return Day(y, m, min(day, Day.daysIn(month: m, year: y)))
    }

    var startOfMonth: Day { Day(year, month, 1) }
    var endOfMonth: Day { Day(year, month, Day.daysIn(month: month, year: year)) }

    // MARK: Foundation bridge

    static var gregorian: Calendar { Calendar(identifier: .gregorian) }

    init(_ date: Date) {
        let c = Day.gregorian.dateComponents([.year, .month, .day], from: date)
        self.init(c.year!, c.month!, c.day!)
    }

    static var today: Day { Day(Date()) }

    func date(hour: Int = 12, minute: Int = 0) -> Date {
        Day.gregorian.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    var iso: String { String(format: "%04d-%02d-%02d", year, month, day) }

    init?(iso: String) {
        let p = iso.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        self.init(validating: p[0], p[1], p[2])
    }

    init?(validating y: Int, _ m: Int, _ d: Int) {
        guard (1900...2200).contains(y), (1...12).contains(m), d >= 1, d <= Day.daysIn(month: m, year: y) else { return nil }
        self.init(y, m, d)
    }
}

extension Day: Codable {
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        let s = try c.decode(String.self)
        guard let d = Day(iso: s) else {
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "Invalid date \(s)")
        }
        self = d
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(iso)
    }
}
