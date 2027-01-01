import AppKit
import Observation
import SwiftUI

/// Fetches a service's logo once and keeps it in the caches folder.
@MainActor @Observable
final class LogoStore {
    static let shared = LogoStore()
    private var images: [String: NSImage] = [:]
    @ObservationIgnored private var requested: Set<String> = []
    @ObservationIgnored private let folder = URL.cachesDirectory.appending(path: "Renewals/Logos")

    func image(_ domain: String) -> NSImage? { Self.host(domain).flatMap { images[$0] } }

    /// "https://www.netflix.com/browse" → "netflix.com"
    nonisolated static func host(_ text: String) -> String? {
        let t = text.trimmingCharacters(in: .whitespaces).lowercased()
        guard let host = URLComponents(string: t.contains("://") ? t : "https://" + t)?.host,
              host.contains(/^[a-z0-9-]+(\.[a-z0-9-]+)*\.[a-z]{2,}$/) else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    func load(_ domain: String) async {
        guard let host = Self.host(domain), images[host] == nil else { return }
        let file = folder.appending(path: host + ".png")
        if let image = NSImage(contentsOf: file) {
            images[host] = image
            return
        }
        guard UserDefaults.standard.object(forKey: "fetchLogos") as? Bool ?? true else { return }
        // Wait for typing to stop, so "example.co" isn't looked up on the way to "example.com".
        try? await Task.sleep(for: .milliseconds(600))
        guard !Task.isCancelled, requested.insert(host).inserted else { return }
        // The site's own icon first; Google's favicon service covers sites that don't publish one there.
        var best: NSImage?
        for url in ["https://\(host)/apple-touch-icon.png", "https://www.google.com/s2/favicons?domain=\(host)&sz=128"] {
            guard let image = await Self.fetch(url) else { continue }
            if image.pixels > best?.pixels ?? 0 { best = image }
            if image.pixels >= 100 { break }
        }
        guard let best, best.pixels >= 32, let png = best.png(side: 128) else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? png.write(to: file)
        images[host] = NSImage(data: png)
    }

    private static func fetch(_ url: String) async -> NSImage? {
        let request = URLRequest(url: URL(string: url)!, timeoutInterval: 10)
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return NSImage(data: data)
    }
}

private extension NSImage {
    var pixels: Int { representations.map(\.pixelsWide).max() ?? 0 }
}

struct SubIconView: View {
    @Environment(Store.self) private var store
    let sub: Subscription
    var size: CGFloat = 32

    var body: some View {
        ZStack {
            switch sub.icon.kind {
            case .logo:
                if let image = LogoStore.shared.image(sub.domain) {
                    Color.white
                    Image(nsImage: image).resizable().interpolation(.high).scaledToFill()
                } else {
                    tint
                    Text(sub.name.prefix(1).uppercased())
                        .font(.system(size: size * 0.48, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                }
            case .emoji:
                tint.opacity(0.25)
                Text(sub.icon.value).font(.system(size: size * 0.55))
            case .symbol:
                tint
                Image(systemName: sub.icon.value).font(.system(size: size * 0.46, weight: .semibold)).foregroundStyle(.white)
            case .image:
                if let image = NSImage(contentsOf: store.iconFolder.appending(path: sub.icon.value)) {
                    Image(nsImage: image).resizable().interpolation(.high).scaledToFill()
                } else {
                    tint
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(.circle)
        .overlay(Circle().strokeBorder(.primary.opacity(0.12), lineWidth: 0.5))
        .task(id: sub.domain) { if sub.icon.kind == .logo, !sub.domain.isEmpty { await LogoStore.shared.load(sub.domain) } }
        .accessibilityHidden(true)
    }

    private var tint: Color { Color(hex: sub.colorHex) }
}

extension Color {
    init(hex: String) {
        let v = UInt32(hex, radix: 16) ?? 0x8E8E93
        self.init(.sRGB, red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255)
    }

    var hex: String {
        let c = NSColor(self).usingColorSpace(.sRGB) ?? .gray
        func byte(_ x: CGFloat) -> Int { Int((min(max(x, 0), 1) * 255).rounded()) }
        return String(format: "%02X%02X%02X", byte(c.redComponent), byte(c.greenComponent), byte(c.blueComponent))
    }

    /// Chart hues, stepped separately for light and dark backgrounds.
    static func chart(_ slot: Int?) -> Color {
        let light = ["257DE0", "F47230", "00B894", "F2A600", "EE7FAC", "008A17", "6A4CE2", "EC4647"]
        let dark = ["338CED", "E76624", "00A888", "D28E05", "E24D8B", "0AAC23", "9887EF", "EB6263"]
        guard let slot, light.indices.contains(slot) else { return .gray }
        return Color(nsColor: NSColor(name: nil) { look in
            NSColor(Color(hex: look.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark[slot] : light[slot]))
        })
    }
}
