import AppKit
import Observation
import UserNotifications

/// Asks GitHub for the latest release and points to its download page. Installing is left to the user.
@MainActor @Observable
final class Updates {
    static let current = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    static let page = URL(string: "https://github.com/FutureMedia/renewals-app/releases/latest")!
    nonisolated static let notificationID = "update"
    private static let api = URL(string: "https://api.github.com/repos/FutureMedia/renewals-app/releases/latest")!

    private(set) var checking = false
    /// The newest version seen so far. Kept between launches so the download link stays and each version notifies once.
    private var latest = UserDefaults.standard.string(forKey: "latestVersion") {
        didSet { UserDefaults.standard.set(latest, forKey: "latestVersion") }
    }

    var available: String? { latest.flatMap { Self.isNewer($0, than: Self.current) ? $0 : nil } }

    nonisolated static func isNewer(_ version: String, than current: String) -> Bool {
        version.compare(current, options: .numeric) == .orderedDescending
    }

    nonisolated static func version(from data: Data) throws -> String {
        struct Release: Decodable { let tag_name: String }
        let tag = try JSONDecoder().decode(Release.self, from: data).tag_name
        return tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
    }

    /// Runs at most once a day and notifies the first time it sees a new version.
    func checkDaily() async {
        let defaults = UserDefaults.standard
        guard Store.isolated == nil, defaults.object(forKey: "checkUpdates") as? Bool ?? true else { return }
        if let last = defaults.object(forKey: "lastUpdateCheck") as? Date, Calendar.current.isDateInToday(last) { return }
        let known = latest
        guard (try? await fetch()) != nil, let available, available != known else { return }
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }
        let content = UNMutableNotificationContent()
        content.title = "Renewals \(available) is available"
        content.body = "You have \(Self.current). Click to open the download page."
        try? await center.add(UNNotificationRequest(identifier: Self.notificationID, content: content, trigger: nil))
    }

    /// Checks right away and shows the result.
    func checkNow() async {
        guard !checking else { return }
        checking = true
        let alert = NSAlert()
        do {
            try await fetch()
            if let available {
                alert.messageText = "Renewals \(available) is available"
                alert.informativeText = "You have \(Self.current). Download the new version and replace the app in your Applications folder."
                alert.addButton(withTitle: "Download")
                alert.addButton(withTitle: "Later")
            } else {
                alert.messageText = "Renewals is up to date"
                alert.informativeText = "\(Self.current) is the latest version."
            }
        } catch {
            alert.messageText = "Couldn’t check for updates"
            alert.informativeText = "Check your internet connection and try again."
        }
        checking = false
        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn, alert.buttons.count == 2 { NSWorkspace.shared.open(Self.page) }
    }

    private func fetch() async throws {
        let (data, _) = try await URLSession.shared.data(from: Self.api)
        latest = try Self.version(from: data)
        UserDefaults.standard.set(Date(), forKey: "lastUpdateCheck")
    }
}
