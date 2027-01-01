import ServiceManagement
import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettings().tabItem { Label("General", systemImage: "gearshape") }
            ListSettings().tabItem { Label("Lists", systemImage: "list.bullet") }
            GroupSettings().tabItem { Label("Categories", systemImage: "tag") }
            DataSettings().tabItem { Label("Data", systemImage: "externaldrive") }
        }
        .frame(width: 540, height: 520)
    }
}

private struct GeneralSettings: View {
    @Environment(Store.self) private var store
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("showMenuBar") private var showMenuBar = true
    @AppStorage("hideDockIcon") private var hideDockIcon = false
    @AppStorage("switcherIcons") private var switcherIcons = false
    @AppStorage("fetchLogos") private var fetchLogos = true
    @AppStorage("checkUpdates") private var checkUpdates = true
    @State private var login = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        @Bindable var store = store
        Form {
            SwiftUI.Section {
                CurrencyPicker(title: "Show totals in", code: $store.library.currency)
                LabeledContent("Exchange rates") {
                    HStack {
                        Text(Date(timeIntervalSince1970: store.rates.updated).formatted(date: .abbreviated, time: .omitted))
                        Button("Update") { Task { await store.updateRates(force: true) } }
                    }
                }
            } footer: {
                VStack(alignment: .leading) {
                    if let e = store.ratesError { Text(e) }
                    Link("Rates By Exchange Rate API", destination: URL(string: "https://www.exchangerate-api.com")!)
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            SwiftUI.Section("Reminders") {
                Picker("Remind me", selection: $store.library.reminderDays) {
                    ForEach(EditorView.reminderOptions, id: \.self) { Text(EditorView.reminder($0)).tag($0) }
                }
                Picker("At", selection: $store.library.reminderHour) {
                    ForEach(0..<24, id: \.self) { Text(store.today.date(hour: $0).formatted(date: .omitted, time: .shortened)).tag($0) }
                }
            }
            SwiftUI.Section("App") {
                Picker("Appearance", selection: $appearance) {
                    Text("System").tag("system")
                    Text("Light").tag("light")
                    Text("Dark").tag("dark")
                }
                Picker("Show views in the toolbar as", selection: $switcherIcons) {
                    Text("Text").tag(false)
                    Text("Icons").tag(true)
                }
                Toggle("Show in menu bar", isOn: $showMenuBar)
                Toggle("Hide Dock icon", isOn: $hideDockIcon).disabled(!showMenuBar)
                Toggle("Open at login", isOn: Binding(get: { login }, set: setLogin))
                if let loginError { Text(loginError).font(.caption).foregroundStyle(.secondary) }
                Toggle(isOn: $fetchLogos) {
                    Text("Download logos")
                    Text("Asks each service’s website, then Google’s icon service, for its icon.").font(.caption).foregroundStyle(.secondary)
                }
            }
            SwiftUI.Section("Updates") {
                LabeledContent("Version \(Updates.current)") {
                    if let version = store.updates.available { Link("Download \(version)", destination: Updates.page) }
                    Button("Check Now") { Task { await store.updates.checkNow() } }.disabled(store.updates.checking)
                }
                Toggle(isOn: $checkUpdates) {
                    Text("Check for updates daily")
                    Text("Asks GitHub for the latest version number.").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .onChange(of: showMenuBar) { AppDelegate.applyDockIcon() }
        .onChange(of: hideDockIcon) { AppDelegate.applyDockIcon() }
    }

    private func setLogin(_ on: Bool) {
        do {
            try on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
            loginError = nil
        } catch {
            loginError = error.localizedDescription
        }
        login = SMAppService.mainApp.status == .enabled
    }
}

private struct ListSettings: View {
    @Environment(Store.self) private var store

    var body: some View {
        @Bindable var store = store
        Form {
            SwiftUI.Section("Monthly budgets in \(store.library.currency)") {
                HStack {
                    Text("All lists")
                    Spacer()
                    BudgetField(budget: $store.library.budget)
                }
                ForEach($store.library.lists) { $list in
                    HStack {
                        TextField("Name", text: $list.name).labelsHidden()
                        BudgetField(budget: $list.budget)
                        RemoveButton(name: list.name) { store.library.lists.removeAll { $0.id == list.id } }
                    }
                }
                Button("Add List") { store.library.lists.append(SubList(name: "New list")) }
            }
            Text("Removing a list keeps its subscriptions. They stay under “All lists”.").font(.caption).foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
    }
}

private struct BudgetField: View {
    @Binding var budget: Double?

    var body: some View {
        AmountField("Budget", value: Binding(get: { budget ?? 0 }, set: { budget = $0 > 0 ? $0 : nil }))
            .labelsHidden().frame(width: 110)
    }
}

private struct GroupSettings: View {
    @Environment(Store.self) private var store

    var body: some View {
        @Bindable var store = store
        Form {
            SwiftUI.Section("Categories") {
                ForEach($store.library.categories) { $c in
                    HStack {
                        Menu {
                            ForEach(0..<8, id: \.self) { i in
                                Button { c.slot = i } label: { Label(Self.names[i], systemImage: c.slot == i ? "checkmark" : "circle") }
                            }
                            Button { c.slot = nil } label: { Label("Grey", systemImage: c.slot == nil ? "checkmark" : "circle") }
                        } label: {
                            Image(systemName: "circle.fill").foregroundStyle(Color.chart(c.slot))
                        }
                        .menuStyle(.button).buttonStyle(.plain).fixedSize().accessibilityLabel("Color of \(c.name)")
                        TextField("Name", text: $c.name).labelsHidden()
                        RemoveButton(name: c.name) { store.library.categories.removeAll { $0.id == c.id } }
                    }
                }
                Button("Add Category") { store.library.categories.append(SubCategory(name: "New category")) }
            }
            SwiftUI.Section("Payment methods") {
                ForEach($store.library.payments) { $p in
                    HStack {
                        TextField("Name", text: $p.name).labelsHidden()
                        RemoveButton(name: p.name) { store.library.payments.removeAll { $0.id == p.id } }
                    }
                }
                Button("Add Payment Method") { store.library.payments.append(PaymentMethod(name: "New method")) }
            }
        }
        .formStyle(.grouped)
    }

    private static let names = ["Blue", "Orange", "Teal", "Yellow", "Pink", "Green", "Violet", "Red"]
}

private struct RemoveButton: View {
    let name: String
    let action: () -> Void

    var body: some View {
        Button(action: action) { Image(systemName: "minus.circle") }
            .buttonStyle(.borderless).help("Remove \(name)").accessibilityLabel("Remove \(name)")
    }
}

private struct DataSettings: View {
    @Environment(Store.self) private var store
    @State private var restoring: Library?

    var body: some View {
        Form {
            SwiftUI.Section {
                LabeledContent("Data folder") {
                    Text(store.folder.path(percentEncoded: false)).lineLimit(2).truncationMode(.middle).textSelection(.enabled)
                }
                HStack {
                    Button("Change…") { changeFolder() }
                    if store.folder != Store.defaultFolder { Button("Use Default") { store.move(to: Store.defaultFolder) } }
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([store.folder]) }
                }
            } footer: {
                Text("To share one library between Macs, pick the same iCloud Drive or Dropbox folder on each.").font(.caption).foregroundStyle(.secondary)
            }
            SwiftUI.Section("Export") {
                Button("Spreadsheet (CSV)…") { Export.csv(store) }
                Button("Calendar (ICS)…") { Export.ics(store) }
            }
            SwiftUI.Section("Backup") {
                Button("Back Up (JSON)…") { Export.backup(store) }
                Button("Restore…") { chooseBackup() }
            }
        }
        .formStyle(.grouped)
        .confirmationDialog("Replace your library with this backup?", isPresented: Binding(get: { restoring != nil }, set: { if !$0 { restoring = nil } }), presenting: restoring) { lib in
            Button("Replace", role: .destructive) { store.library = lib }
        } message: { lib in
            Text("The backup has \(lib.subscriptions.count) subscriptions. Your current \(store.library.subscriptions.count) will be replaced.")
        }
    }

    private func changeFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Use Folder"
        if panel.runModal() == .OK, let url = panel.url { store.move(to: url) }
    }

    private func chooseBackup() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { restoring = try JSONDecoder().decode(Library.self, from: Data(contentsOf: url)) } catch {
            store.alert = "That file isn’t a Renewals backup."
        }
    }
}
