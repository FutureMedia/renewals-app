import SwiftUI
import UniformTypeIdentifiers
import Vision

struct ImportView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var found: [ImportCandidate]?
    @State private var selected: Set<UUID> = []
    @State private var busy = false
    @State private var error: String?
    @State private var targeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if found != nil { results } else { source }
        }
        .padding(20)
        .frame(width: 580, height: 540)
    }

    // MARK: Step 1

    @ViewBuilder private var source: some View {
        Text("Import subscriptions").font(.title3.weight(.semibold))
        VStack(spacing: 10) {
            Image(systemName: "square.and.arrow.down").font(.system(size: 26)).foregroundStyle(.secondary)
            Text("Drop a file here").font(.headline)
            Text("A CSV exported from Google Sheets or Notion, a text file,\nor a screenshot of your App Store subscriptions.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
            Button("Choose Files…") { choose() }
        }
        .frame(maxWidth: .infinity, minHeight: 190)
        .background(.primary.opacity(targeted ? 0.1 : 0.04), in: .rect(cornerRadius: 14))
        .overlay { if busy { ProgressView().padding().background(.regularMaterial, in: .rect(cornerRadius: 10)) } }
        .dropDestination(for: URL.self) { urls, _ in
            Task { await read(urls) }
            return true
        } isTargeted: { targeted = $0 }
        Text("Or paste text, one subscription per line")
        TextEditor(text: $text)
            .font(.body.monospaced()).scrollContentBackground(.hidden).padding(8)
            .background(.primary.opacity(0.04), in: .rect(cornerRadius: 10))
            .overlay(alignment: .topLeading) {
                if text.isEmpty {
                    Text("Netflix 15.99 USD monthly 2027-01-12\n1Password $35.88/year, Feb 3")
                        .font(.body.monospaced()).foregroundStyle(.tertiary).padding(.horizontal, 13).padding(.vertical, 8).allowsHitTesting(false)
                }
            }
        if let error { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.secondary) }
        HStack {
            Spacer()
            Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
            Button("Continue") { show(store.importer.parse(text)) }
                .keyboardShortcut(.defaultAction).disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.commaSeparatedText, .tabSeparatedText, .plainText, .image]
        if panel.runModal() == .OK { Task { await read(panel.urls) } }
    }

    private func read(_ urls: [URL]) async {
        busy = true
        defer { busy = false }
        var all: [ImportCandidate] = []
        for url in urls {
            let isImage = UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) == true
            var encoding = String.Encoding.utf8
            let content = isImage ? await Self.recognize(url) : try? String(contentsOf: url, usedEncoding: &encoding)
            all += store.importer.parse(content ?? "")
        }
        show(all)
    }

    private func show(_ list: [ImportCandidate]) {
        guard !list.isEmpty else {
            error = "No subscriptions found. Each one needs at least a name and a price."
            return
        }
        error = nil
        selected = Set(list.filter { !exists($0) }.map(\.id))
        found = list
    }

    private func exists(_ c: ImportCandidate) -> Bool {
        store.library.subscriptions.contains { $0.name.caseInsensitiveCompare(c.name) == .orderedSame }
    }

    /// On-device text recognition, put back into visual rows from top to bottom.
    nonisolated static func recognize(_ url: URL) async -> String? {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        guard (try? VNImageRequestHandler(url: url).perform([request])) != nil else { return nil }
        let items = (request.results ?? []).compactMap { o in o.topCandidates(1).first.map { (box: o.boundingBox, text: $0.string) } }
            .sorted { $0.box.midY > $1.box.midY }
        var rows: [[(box: CGRect, text: String)]] = []
        for item in items {
            if let last = rows.last?.last, abs(last.box.midY - item.box.midY) < min(last.box.height, item.box.height) * 0.5 {
                rows[rows.count - 1].append(item)
            } else {
                rows.append([item])
            }
        }
        return rows.map { $0.sorted { $0.box.minX < $1.box.minX }.map(\.text).joined(separator: "  ") }.joined(separator: "\n")
    }

    // MARK: Step 2

    @ViewBuilder private var results: some View {
        let list = found ?? []
        let unanswered = list.filter { selected.contains($0.id) && $0.cycle == nil }.count
        HStack {
            Text("\(list.count) found").font(.title3.weight(.semibold))
            Spacer()
            Button(selected.count == list.count ? "Select None" : "Select All") {
                selected = selected.count == list.count ? [] : Set(list.map(\.id))
            }
        }
        List(Binding(get: { found ?? [] }, set: { found = $0 })) { $c in
            HStack(spacing: 10) {
                Toggle("Import \(c.name)", isOn: Binding(get: { selected.contains(c.id) }, set: { if $0 { selected.insert(c.id) } else { selected.remove(c.id) } }))
                    .labelsHidden()
                SubIconView(sub: store.newSubscription(name: c.name, service: Catalog.match(c.name), day: c.start), size: 30)
                VStack(alignment: .leading, spacing: 1) {
                    TextField("Name", text: $c.name).textFieldStyle(.plain).fontWeight(.medium)
                    if exists(c) { Text("Already in your library").font(.caption).foregroundStyle(.secondary) }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 1) {
                    Text(store.money(c.amount, c.currency)).monospacedDigit()
                    Text(c.start.date().formatted(date: .abbreviated, time: .omitted)).font(.caption).foregroundStyle(.secondary)
                }
                Picker("Billed", selection: $c.cycle) {
                    if c.cycle == nil { Text("Choose…").tag(Cycle?.none) }
                    ForEach(Cycle.presets + (c.cycle.map { Cycle.presets.contains($0) ? [] : [$0] } ?? []), id: \.self) { Text($0.label).tag(Optional($0)) }
                }
                .labelsHidden().frame(width: 124)
            }
            .padding(.vertical, 4)
        }
        .listStyle(.bordered)
        HStack {
            Button("Back") { found = nil }
            Spacer()
            if unanswered > 0 { Text("Choose how \(unanswered) \(unanswered == 1 ? "is" : "are") billed").foregroundStyle(.secondary) }
            Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
            Button("Import \(selected.count)") {
                store.add(list.filter { selected.contains($0.id) })
                dismiss()
            }
            .keyboardShortcut(.defaultAction).disabled(selected.isEmpty || unanswered > 0)
        }
    }
}
