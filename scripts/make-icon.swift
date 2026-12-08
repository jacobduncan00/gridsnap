// Renders the app icon (a 3×3 grid with a highlighted tile region) into an .iconset folder.
// Usage: swift make-icon.swift <output.iconset>
import AppKit

func render(size: Int) -> Data {
    let s = CGFloat(size)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let inset = s * 0.055
    let body = NSRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let bodyPath = NSBezierPath(roundedRect: body, xRadius: s * 0.225, yRadius: s * 0.225)
    NSGradient(colors: [NSColor(red: 0.20, green: 0.22, blue: 0.30, alpha: 1),
                        NSColor(red: 0.08, green: 0.09, blue: 0.14, alpha: 1)])!.draw(in: bodyPath, angle: -90)

    let pad = s * 0.20
    let grid = body.insetBy(dx: pad - inset, dy: pad - inset)
    let gap = s * 0.035
    let cell = (grid.width - gap * 2) / 3
    for r in 0..<3 {
        for c in 0..<3 {
            let rect = NSRect(x: grid.minX + CGFloat(c) * (cell + gap),
                              y: grid.minY + CGFloat(2 - r) * (cell + gap), width: cell, height: cell)
            NSColor.white.withAlphaComponent(0.13).setFill()
            NSBezierPath(roundedRect: rect, xRadius: cell * 0.18, yRadius: cell * 0.18).fill()
        }
    }
    // Highlighted 2×2 region (top-left) in accent blue.
    let hl = NSRect(x: grid.minX, y: grid.minY + (cell + gap), width: cell * 2 + gap, height: cell * 2 + gap)
    let hlPath = NSBezierPath(roundedRect: hl, xRadius: cell * 0.22, yRadius: cell * 0.22)
    NSGradient(colors: [NSColor(red: 0.30, green: 0.62, blue: 1.0, alpha: 1),
                        NSColor(red: 0.16, green: 0.42, blue: 0.95, alpha: 1)])!.draw(in: hlPath, angle: -90)

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.iconset"
try FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try render(size: base).write(to: URL(fileURLWithPath: "\(out)/icon_\(base)x\(base).png"))
    try render(size: base * 2).write(to: URL(fileURLWithPath: "\(out)/icon_\(base)x\(base)@2x.png"))
}
