import AppKit

/// AppKit uses a bottom-left origin anchored to the primary display; the Accessibility API uses a
/// top-left origin anchored to the same display. All grid math is done in the top-left ("AX") space,
/// and these helpers convert at the edges.
enum ScreenMath {
    static var primaryHeight: CGFloat { NSScreen.screens.first?.frame.height ?? 0 }

    /// The conversion is its own inverse (a vertical flip about the primary display's height).
    static func flip(_ r: CGRect) -> CGRect {
        CGRect(x: r.minX, y: primaryHeight - r.maxY, width: r.width, height: r.height)
    }

    /// Usable area of a screen (menu bar and Dock excluded) in AX coordinates.
    static func visibleFrame(of screen: NSScreen) -> CGRect { flip(screen.visibleFrame) }

    /// The screen that holds most of a window (AX coordinates).
    static func screen(containing axFrame: CGRect) -> NSScreen? {
        var best: (screen: NSScreen, area: CGFloat)?
        for s in NSScreen.screens {
            let i = flip(s.frame).intersection(axFrame)
            let area = i.isNull ? 0 : i.width * i.height
            if area > (best?.area ?? -1) { best = (s, area) }
        }
        return best?.screen ?? NSScreen.main
    }
}
