import AppKit

/// A click-through, screen-sized overlay that shows where the window will land. The box is a single
/// CALayer, so moving it while you drag is GPU-composited and costs next to nothing.
final class PreviewWindow: NSWindow {
    private let box = CALayer()
    private var isShown = false
    var animated = true

    init(screen: NSScreen) {
        super.init(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        isReleasedWhenClosed = false
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]

        let root = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
        root.wantsLayer = true
        box.cornerRadius = 12
        box.cornerCurve = .continuous
        box.borderWidth = 2
        box.opacity = 0
        box.actions = ["position": NSNull(), "bounds": NSNull(), "opacity": NSNull()] // we animate explicitly
        root.layer?.addSublayer(box)
        contentView = root
        updateColors()
    }

    private func updateColors() {
        // Resolve the dynamic accent colour under the current appearance.
        effectiveAppearance.performAsCurrentDrawingAppearance {
            box.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.22).cgColor
            box.borderColor = NSColor.controlAccentColor.withAlphaComponent(0.95).cgColor
        }
    }

    /// `rect` is in AX (top-left origin, y-down) coordinates.
    func show(_ rect: CGRect) {
        let ns = ScreenMath.flip(rect)
        let local = ns.offsetBy(dx: -frame.minX, dy: -frame.minY)

        if !isShown {
            updateColors()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            box.frame = local
            CATransaction.commit()
            fade(to: 1)
            isShown = true
        } else {
            CATransaction.begin()
            if animated {
                CATransaction.setAnimationDuration(0.10)
                CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.3, 1))
                let a = CABasicAnimation(keyPath: "bounds")
                a.fromValue = box.presentation()?.bounds ?? box.bounds
                a.toValue = CGRect(origin: .zero, size: local.size)
                let p = CABasicAnimation(keyPath: "position")
                p.fromValue = box.presentation()?.position ?? box.position
                p.toValue = CGPoint(x: local.midX, y: local.midY)
                for anim in [a, p] {
                    anim.duration = 0.10
                    anim.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.3, 1)
                }
                box.add(a, forKey: "bounds")
                box.add(p, forKey: "position")
            } else {
                CATransaction.setDisableActions(true)
            }
            box.bounds = CGRect(origin: .zero, size: local.size)
            box.position = CGPoint(x: local.midX, y: local.midY)
            CATransaction.commit()
        }
    }

    func hide() {
        guard isShown else { return }
        isShown = false
        fade(to: 0)
    }

    private func fade(to value: Float) {
        let a = CABasicAnimation(keyPath: "opacity")
        a.fromValue = box.presentation()?.opacity ?? box.opacity
        a.toValue = value
        a.duration = animated ? 0.08 : 0
        box.add(a, forKey: "opacity")
        box.opacity = value
    }
}
