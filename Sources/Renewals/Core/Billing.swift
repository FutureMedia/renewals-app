import Foundation

extension Subscription {
    var firstCharge: Day { start.adding(days: trialDays) }

    var price: Double { prices.last?.amount ?? 0 }

    func price(on day: Day) -> Double {
        (prices.last { $0.from <= day } ?? prices.first)?.amount ?? 0
    }

    /// The nth charge, always counted from the first one so month-end dates don't drift (31 → 28 → 31).
    private func charge(_ n: Int) -> Day {
        switch cycle.unit {
        case .once: firstCharge
        case .day: firstCharge.adding(days: n * cycle.count)
        case .week: firstCharge.adding(days: n * cycle.count * 7)
        case .month: firstCharge.adding(months: n * cycle.count)
        case .year: firstCharge.adding(months: n * cycle.count * 12)
        }
    }

    func charges(from: Day, through: Day) -> [Day] {
        let last = end.map { min(through, $0.adding(days: -1)) } ?? through
        if cycle.unit == .once {
            return firstCharge >= from && firstCharge <= last ? [firstCharge] : []
        }
        var n = switch cycle.unit {
        case .once: 0
        case .day: (from.ordinal - firstCharge.ordinal) / cycle.count
        case .week: (from.ordinal - firstCharge.ordinal) / (cycle.count * 7)
        case .month: (from.monthIndex - firstCharge.monthIndex) / cycle.count
        case .year: (from.monthIndex - firstCharge.monthIndex) / (cycle.count * 12)
        }
        n = max(0, n)
        var result: [Day] = []
        while true {
            let day = charge(n)
            if day > last { return result }
            if day >= from { result.append(day) }
            n += 1
        }
    }

    func nextCharge(onOrAfter day: Day) -> Day? {
        let span = switch cycle.unit {
        case .once: 0
        case .day: cycle.count
        case .week: cycle.count * 7
        case .month: cycle.count * 31
        case .year: cycle.count * 366
        }
        return charges(from: day, through: max(day, firstCharge).adding(days: span)).first
    }

    enum Status { case active, trial, cancelled, ended }

    func status(on today: Day) -> Status {
        if let end { return end <= today ? .ended : .cancelled }
        if cycle.unit == .once { return firstCharge < today ? .ended : .active }
        return trialDays > 0 && today < firstCharge ? .trial : .active
    }

    /// Cancels at the end of the period already paid for, or the end of the trial.
    mutating func cancel(today: Day) {
        end = nextCharge(onOrAfter: today.adding(days: 1)) ?? today
    }
}

struct Charge: Identifiable, Hashable {
    let sub: Subscription
    let day: Day
    /// In the subscription's own currency.
    let amount: Double
    /// In the library's currency.
    let converted: Double

    var id: String { sub.id.uuidString + day.iso }
    var endsTrial: Bool { sub.trialDays > 0 && day == sub.firstCharge }
}

/// Every total in the app is computed from here.
struct Ledger {
    let subs: [Subscription]
    let currency: String
    let rates: RateTable

    func charges(from: Day, through: Day) -> [Charge] {
        subs.flatMap { sub in
            sub.charges(from: from, through: through).map { day in
                let amount = sub.price(on: day)
                return Charge(sub: sub, day: day, amount: amount,
                              converted: rates.convert(amount, from: sub.currency, to: currency))
            }
        }
        .sorted { ($0.day, $0.sub.name) < ($1.day, $1.sub.name) }
    }

    func charges(year: Int) -> [Charge] { charges(from: Day(year, 1, 1), through: Day(year, 12, 31)) }

    func monthTotals(year: Int) -> [Double] {
        charges(year: year).reduce(into: Array(repeating: 0, count: 12)) { $0[$1.day.month - 1] += $1.converted }
    }

    enum MonthKind: String { case light = "Light month", regular = "Regular month", heavy = "Expensive month" }

    /// Compares a month with the average of that year's months that have any charges.
    func kind(ofMonth day: Day) -> MonthKind? {
        let totals = monthTotals(year: day.year)
        let active = totals.filter { $0 > 0 }
        let total = totals[day.month - 1]
        guard total > 0 else { return nil }
        let ratio = total / (active.total / Double(active.count))
        return ratio > 1.2 ? .heavy : ratio < 0.8 ? .light : .regular
    }
}

extension Sequence where Element == Double {
    var total: Double { reduce(0, +) }
}

extension Sequence where Element == Charge {
    var total: Double { reduce(0) { $0 + $1.converted } }
}
