// Draws the app icon: a calendar page with the R logo on top. Usage: swift icon.swift out.iconset
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments[1])
try! FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

// The logo's dark orange R disappears against the green tile, so the icon draws it in cream.
let svg = try! String(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "../logos/logo-r-purple.svg"), encoding: .utf8)
    .replacingOccurrences(of: "url(#logo-r-purple-letter)", with: "#FFF3D6")
let logo = NSImage(data: Data(svg.utf8))!
let logoSize: CGFloat = 742, logoAlpha: CGFloat = 0.9 // 742 is 90% of the tile width

func draw(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(px) / 1024
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.scaleBy(x: s, y: s)
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186)
    NSGradient(starting: NSColor(srgbRed: 0.10, green: 0.36, blue: 0.34, alpha: 1), ending: NSColor(srgbRed: 0.05, green: 0.20, blue: 0.22, alpha: 1))!.draw(in: tile, angle: -90)
    let size: CGFloat = 132, gap: CGFloat = 32, x0: CGFloat = 200
    for row in 0..<4 {
        for col in 0..<4 {
            NSColor(white: 1, alpha: 0.16).setFill()
            NSBezierPath(roundedRect: NSRect(x: x0 + CGFloat(col) * (size + gap), y: x0 + CGFloat(row) * (size + gap), width: size, height: size), xRadius: 34, yRadius: 34).fill()
        }
    }
    // Slightly see-through, so the calendar squares show behind it.
    logo.draw(in: NSRect(x: 512 - logoSize / 2, y: 512 - logoSize / 2, width: logoSize, height: logoSize), from: .zero, operation: .sourceOver, fraction: logoAlpha)
    NSGraphicsContext.current!.flushGraphics()
    return rep.representation(using: .png, properties: [:])!
}

for pt in [16, 32, 128, 256, 512] {
    try! draw(pt).write(to: out.appending(path: "icon_\(pt)x\(pt).png"))
    try! draw(pt * 2).write(to: out.appending(path: "icon_\(pt)x\(pt)@2x.png"))
}
