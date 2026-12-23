// Draws the app icon: swift scripts/make-icon.swift <out.iconset>
import AppKit

let dir = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
for pt in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let px = pt * scale, s = Double(px)
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                                   hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        let tile = NSRect(x: s * 0.1, y: s * 0.1, width: s * 0.8, height: s * 0.8)
        NSGradient(starting: NSColor(red: 0.16, green: 0.55, blue: 0.95, alpha: 1), ending: NSColor(red: 0.07, green: 0.27, blue: 0.65, alpha: 1))!
            .draw(in: NSBezierPath(roundedRect: tile, xRadius: s * 0.18, yRadius: s * 0.18), angle: -90)
        let conf = NSImage.SymbolConfiguration(pointSize: s * 0.42, weight: .medium).applying(.init(paletteColors: [.white]))
        let sym = NSImage(systemSymbolName: "crop", accessibilityDescription: nil)!.withSymbolConfiguration(conf)!
        sym.draw(in: NSRect(x: (s - sym.size.width) / 2, y: (s - sym.size.height) / 2, width: sym.size.width, height: sym.size.height))
        NSGraphicsContext.restoreGraphicsState()
        try rep.representation(using: .png, properties: [:])!
            .write(to: dir.appendingPathComponent("icon_\(pt)x\(pt)\(scale == 2 ? "@2x" : "").png"))
    }
}
