// Renders the background image for the installer DMG window (660×400 pt, written at 2× for Retina).
// Usage: swift make-dmg-background.swift <output.png>
//
// The icon slots are fixed by scripts/make-dmg.sh: the app at (165, 190) and Applications at (495, 190),
// measured from the top-left of the window. Keep the two in sync.
import AppKit

let width: CGFloat = 660, height: CGFloat = 400
let scale = 2
let px = Int(width) * scale, py = Int(height) * scale

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: py, bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
rep.size = NSSize(width: width, height: height) // 144 dpi, so Finder lays it out at 660×400 pt

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

// A mid-tone indigo reads fine behind both the light-mode (black) and dark-mode (white) Finder labels.
NSGradient(colors: [NSColor(red: 0.46, green: 0.50, blue: 0.76, alpha: 1),
                    NSColor(red: 0.30, green: 0.34, blue: 0.62, alpha: 1)])!
    .draw(in: NSRect(x: 0, y: 0, width: width, height: height), angle: -90)

func centered(_ s: String, size: CGFloat, weight: NSFont.Weight, alpha: CGFloat, centerY: CGFloat) {
    let attrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: size, weight: weight),
        .foregroundColor: NSColor.white.withAlphaComponent(alpha),
    ]
    let str = NSAttributedString(string: s, attributes: attrs)
    let sz = str.size()
    str.draw(at: NSPoint(x: (width - sz.width) / 2, y: centerY - sz.height / 2))
}

// y is measured from the bottom here, so "from the top" values are flipped.
centered("Drag GridSnap to Applications", size: 22, weight: .semibold, alpha: 0.95, centerY: height - 52)
centered("Then open it from Applications or Spotlight", size: 13, weight: .regular, alpha: 0.65, centerY: height - 82)

// Arrow between the two icon slots (icons are centered at y = 190 from the top).
let cy = height - 190
let arrow = NSBezierPath()
arrow.lineWidth = 6
arrow.lineCapStyle = .round
arrow.lineJoinStyle = .round
arrow.move(to: NSPoint(x: 290, y: cy))
arrow.line(to: NSPoint(x: 370, y: cy))
arrow.move(to: NSPoint(x: 350, y: cy + 20))
arrow.line(to: NSPoint(x: 372, y: cy))
arrow.line(to: NSPoint(x: 350, y: cy - 20))
NSColor.white.withAlphaComponent(0.85).setStroke()
arrow.stroke()

NSGraphicsContext.restoreGraphicsState()

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "dmg-background.png"
try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
