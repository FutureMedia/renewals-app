import Foundation

enum Exporter {
    static let header = ["Name", "Amount", "Currency", "Cycle", "Start", "Trial days", "Ends", "Category", "List", "Payment method", "Website", "Notes"]

    static func csv(_ lib: Library) -> String {
        let rows = lib.subscriptions.map { s in
            [s.name, plain(s.price), s.currency, s.cycle.label, s.start.iso, s.trialDays > 0 ? "\(s.trialDays)" : "",
             s.end?.iso ?? "", lib.category(s.categoryID)?.name ?? "", lib.list(s.listID)?.name ?? "",
             lib.payment(s.paymentID)?.name ?? "", s.domain, s.notes]
        }
        return ([header] + rows).map { $0.map(field).joined(separator: ",") }.joined(separator: "\r\n") + "\r\n"
    }

    /// Up to 6 decimals, no grouping, always a dot.
    static func plain(_ value: Double) -> String {
        value.formatted(.number.grouping(.never).precision(.fractionLength(0...6)).locale(Locale(identifier: "en_US_POSIX")))
    }

    private static func field(_ s: String) -> String {
        s.contains(where: { ",\"\n\r\r\n;\t".contains($0) }) ? "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : s
    }

    // MARK: iCalendar

    static func ics(_ lib: Library, today: Day) -> String {
        var lines = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Renewals//EN", "X-WR-CALNAME:Renewals"]
        for s in lib.subscriptions {
            guard s.nextCharge(onOrAfter: today) != nil else { continue }
            let price = s.price.formatted(.currency(code: s.currency))
            lines += ["BEGIN:VEVENT", "UID:\(s.id.uuidString)@renewals", "DTSTAMP:\(stamp(today))T000000Z",
                      "DTSTART;VALUE=DATE:\(stamp(s.firstCharge))", "SUMMARY:\(escape("\(s.name) – \(price)"))", "TRANSP:TRANSPARENT"]
            if let rule = rule(s) { lines.append("RRULE:" + rule) }
            let days = s.reminderDays ?? lib.reminderDays
            if days >= 0 {
                // All-day events start at midnight, so shift the alarm to the chosen hour.
                let hours = days * 24 - lib.reminderHour
                let trigger = hours > 0 ? "-PT\(hours)H" : "PT\(-hours)H"
                lines += ["BEGIN:VALARM", "ACTION:DISPLAY", "DESCRIPTION:\(escape(s.name))", "TRIGGER:\(trigger)", "END:VALARM"]
            }
            lines.append("END:VEVENT")
        }
        lines.append("END:VCALENDAR")
        return lines.map(fold).joined(separator: "\r\n") + "\r\n"
    }

    static func rule(_ s: Subscription) -> String? {
        let day = s.firstCharge.day
        // Plain MONTHLY rules skip short months; picking the last matching day clamps like the app does.
        let clamp = day > 28 ? ";BYMONTHDAY=" + (28...day).map(String.init).joined(separator: ",") + ";BYSETPOS=-1" : ""
        var rule: String
        switch s.cycle.unit {
        case .once: return nil
        case .day: rule = "FREQ=DAILY;INTERVAL=\(s.cycle.count)"
        case .week: rule = "FREQ=WEEKLY;INTERVAL=\(s.cycle.count)"
        case .month: rule = "FREQ=MONTHLY;INTERVAL=\(s.cycle.count)" + clamp
        case .year:
            rule = "FREQ=YEARLY;INTERVAL=\(s.cycle.count)"
            if s.firstCharge.month == 2, day == 29 { rule += ";BYMONTH=2" + clamp }
        }
        if let end = s.end { rule += ";UNTIL=" + stamp(end.adding(days: -1)) }
        return rule
    }

    private static func stamp(_ d: Day) -> String { d.iso.replacingOccurrences(of: "-", with: "") }

    private static func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: ";", with: "\\;")
            .replacingOccurrences(of: ",", with: "\\,").replacingOccurrences(of: "\n", with: "\\n")
    }

    /// RFC 5545 limits lines to 75 octets.
    private static func fold(_ line: String) -> String {
        var out = "", width = 0
        for c in line {
            let n = String(c).utf8.count
            if width + n > 74 { out += "\r\n "; width = 1 }
            out.append(c)
            width += n
        }
        return out
    }
}
