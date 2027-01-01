import Foundation
import UserNotifications

/// Turns upcoming charges into local notifications.
@MainActor
final class Reminders {
    private var pending: Task<Void, Never>?

    func schedule(_ lib: Library, today: Day) {
        // Test runs use an isolated library and must not touch the real notification queue.
        guard Store.isolated == nil else { return }
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            let requests = Self.requests(lib, today: today, now: Date())
            let center = UNUserNotificationCenter.current()
            if !requests.isEmpty {
                guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true, !Task.isCancelled else { return }
            }
            center.removeAllPendingNotificationRequests()
            for r in requests { try? await center.add(r) }
        }
    }

    static func requests(_ lib: Library, today: Day, now: Date) -> [UNNotificationRequest] {
        var items: [(fire: Date, sub: Subscription, day: Day, days: Int)] = []
        for s in lib.subscriptions {
            let days = s.reminderDays ?? lib.reminderDays
            guard days >= 0 else { continue }
            for day in s.charges(from: today, through: today.adding(days: 400)).prefix(12) {
                let fire = day.adding(days: -days).date(hour: lib.reminderHour)
                if fire > now { items.append((fire, s, day, days)) }
            }
        }
        // macOS keeps at most 64 pending notifications per app; the queue refills daily.
        return items.sorted { $0.fire < $1.fire }.prefix(60).map { item in
            let content = UNMutableNotificationContent()
            let when = switch item.days {
            case 0: "today"
            case 1: "tomorrow"
            default: "in \(item.days) days"
            }
            let trial = item.sub.trialDays > 0 && item.day == item.sub.firstCharge
            content.title = trial ? "\(item.sub.name) trial ends \(when)" : "\(item.sub.name) renews \(when)"
            if item.sub.cycle.unit == .once { content.title = "\(item.sub.name) is due \(when)" }
            let price = item.sub.price(on: item.day).formatted(.currency(code: item.sub.currency))
            let date = item.day.date().formatted(.dateTime.weekday(.wide).day().month(.wide))
            content.body = trial ? "Cancel before \(date) to avoid paying \(price)." : "\(price) on \(date)."
            content.sound = .default
            let parts = Day.gregorian.dateComponents([.year, .month, .day, .hour, .minute], from: item.fire)
            return UNNotificationRequest(identifier: item.sub.id.uuidString + item.day.iso, content: content,
                                         trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
        }
    }
}
