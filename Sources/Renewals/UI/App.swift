import ServiceManagement
import SwiftUI
import UserNotifications

@main
struct RenewalsApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var store = Store()
    @AppStorage("showMenuBar") private var showMenuBar = true
    @AppStorage("appearance") private var appearance = "system"

    var body: some Scene {
        Window("Renewals", id: "main") {
            MainView()
                .environment(store)
                .onChange(of: appearance, initial: true) { applyAppearance() }
        }
        .defaultSize(width: 1040, height: 760)
        .windowResizability(.contentMinSize)
        .commands { AppCommands(store: store) }

        Settings { SettingsView().environment(store) }

        MenuBarExtra("Renewals", systemImage: "calendar.badge.clock", isInserted: $showMenuBar) {
            MenuBarView().environment(store)
        }
        .menuBarExtraStyle(.window)
    }

    private func applyAppearance() {
        NSApp.appearance = switch appearance {
        case "light": NSAppearance(named: .aqua)
        case "dark": NSAppearance(named: .darkAqua)
        default: nil
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        Self.applyDockIcon()
        UNUserNotificationCenter.current().delegate = self
    }

    /// The update check often runs as the app comes to the front, where macOS would otherwise hide its notification.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        notification.request.identifier == Updates.notificationID ? [.banner, .list] : []
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard response.notification.request.identifier == Updates.notificationID else { return }
        await MainActor.run { _ = NSWorkspace.shared.open(Updates.page) }
    }

    /// Stay alive in the menu bar; quit with the window when there is no menu bar icon to return to.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !(UserDefaults.standard.object(forKey: "showMenuBar") as? Bool ?? true)
    }

    static func applyDockIcon() {
        let hidden = UserDefaults.standard.bool(forKey: "hideDockIcon") && (UserDefaults.standard.object(forKey: "showMenuBar") as? Bool ?? true)
        NSApp.setActivationPolicy(hidden ? .accessory : .regular)
    }
}

enum Screen: String, CaseIterable, Identifiable {
    case calendar = "Calendar", all = "All", statistics = "Statistics"
    var id: Self { self }

    var icon: String {
        switch self {
        case .calendar: "calendar"
        case .all: "list.bullet"
        case .statistics: "chart.pie"
        }
    }
}

struct AppCommands: Commands {
    let store: Store
    @AppStorage("section") private var section = Screen.calendar

    var body: some Commands {
        CommandGroup(after: .appInfo) {
            Button("Check for Updates…") { Task { await store.updates.checkNow() } }.disabled(store.updates.checking)
        }
        CommandGroup(replacing: .newItem) {
            Button("New Subscription…") { store.adding = .init(day: store.today) }.keyboardShortcut("n")
            Button("Import…") { store.importing = true }.keyboardShortcut("i")
            Menu("Export") {
                Button("Spreadsheet (CSV)…") { Export.csv(store) }
                Button("Calendar (ICS)…") { Export.ics(store) }
                Button("Backup (JSON)…") { Export.backup(store) }
            }
        }
        CommandGroup(before: .toolbar) {
            ForEach(Array(Screen.allCases.enumerated()), id: \.element) { i, s in
                Button(s.rawValue) { section = s }.keyboardShortcut(KeyEquivalent(Character("\(i + 1)")))
            }
            Divider()
        }
    }
}

struct MainView: View {
    @Environment(Store.self) private var store
    @AppStorage("switcherIcons") private var switcherIcons = false
    @AppStorage("section") private var section = Screen.calendar

    var body: some View {
        @Bindable var store = store
        Group {
            switch section {
            case .calendar: CalendarView()
            case .all: AllView()
            case .statistics: StatsView()
            }
        }
        .frame(minWidth: 900, minHeight: 640)
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Picker("List", selection: $store.listFilter) {
                    Text("All lists").tag(UUID?.none)
                    Divider()
                    ForEach(store.library.lists) { Text($0.name).tag(Optional($0.id)) }
                }
                .help("Show one list")
            }
            ToolbarItem(placement: .principal) {
                Picker("View", selection: $section) {
                    ForEach(Screen.allCases) { screen in
                        if switcherIcons {
                            Image(systemName: screen.icon).help(screen.rawValue).accessibilityLabel(screen.rawValue).tag(screen)
                        } else {
                            Text(screen.rawValue).tag(screen)
                        }
                    }
                }
                .pickerStyle(.segmented)
                // AppKit's segmented control keeps old images when its segments turn into text, so rebuild it.
                .id(switcherIcons)
            }
            ToolbarItem(placement: .primaryAction) {
                Button { store.adding = .init(day: store.today) } label: { Label("Add subscription", systemImage: "plus") }
                    .help("Add subscription (⌘N)")
            }
        }
        .sheet(item: $store.adding) { AddView(day: $0.day) }
        .sheet(item: $store.editing) { EditorView(sub: $0, isNew: false) }
        .sheet(isPresented: $store.importing) { ImportView() }
        .alert("Renewals", isPresented: Binding(get: { store.alert != nil }, set: { if !$0 { store.alert = nil } })) {
            Button("OK") {}
        } message: { Text(store.alert ?? "") }
        .onChange(of: store.library.lists) { _, lists in
            if let f = store.listFilter, !lists.contains(where: { $0.id == f }) { store.listFilter = nil }
        }
    }
}

struct EmptyLibraryView: View {
    @Environment(Store.self) private var store

    var body: some View {
        ContentUnavailableView {
            Label("No subscriptions yet", systemImage: "calendar.badge.plus")
        } description: {
            Text("Add one by hand, or import a spreadsheet, some text or an App Store screenshot.")
        } actions: {
            Button("Add Subscription") { store.adding = .init(day: store.today) }.buttonStyle(.borderedProminent)
            Button("Import…") { store.importing = true }
        }
    }
}
