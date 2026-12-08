import AppKit
import GridSnapCore

/// Borderless panel that can take keyboard focus without activating the app, so the window you're
/// about to move stays frontmost.
final class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init(contentRect: NSRect) {
        super.init(contentRect: contentRect,
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .popUpMenu
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        acceptsMouseMovedEvents = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
    }
}

/// The panel's visual content: translucent glass backdrop, a header (target app, grid size, controls),
/// the grid itself, and a hint footer.
final class PanelContentView: NSView {
    static let width: CGFloat = 460
    static let pad: CGFloat = 14
    static let headerHeight: CGFloat = 46
    static let footerHeight: CGFloat = 30
    static let cornerRadius: CGFloat = 20

    let gridView = GridView()
    let closeButton = PanelContentView.iconButton("xmark", "Close")
    let gearButton = PanelContentView.iconButton("gearshape", "Settings")
    private let iconView = NSImageView()
    private let nameLabel = PanelContentView.label(size: 13, weight: .semibold, color: .labelColor)
    private let sizeLabel = PanelContentView.label(size: 12, weight: .medium, color: .secondaryLabelColor, mono: true)
    private let hintLabel = PanelContentView.label(size: 10.5, weight: .regular, color: .tertiaryLabelColor)
    private let host = NSView() // where content lives (inside the glass on macOS 26+)

    /// Panel size for a screen with the given (visible) aspect ratio — the grid mirrors the screen's shape.
    static func panelSize(forScreenAspect aspect: CGFloat) -> NSSize {
        let gridW = width - pad * 2
        let gridH = min(max(gridW * aspect, 190), 330)
        return NSSize(width: width, height: headerHeight + gridH + footerHeight)
    }

    init(size: NSSize) {
        super.init(frame: NSRect(origin: .zero, size: size))
        wantsLayer = true

        host.frame = bounds
        host.autoresizingMask = [.width, .height]

        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView(frame: bounds)
            glass.autoresizingMask = [.width, .height]
            glass.cornerRadius = Self.cornerRadius
            glass.contentView = host
            addSubview(glass)
        } else {
            let fx = NSVisualEffectView(frame: bounds)
            fx.autoresizingMask = [.width, .height]
            fx.material = .popover
            fx.blendingMode = .behindWindow
            fx.state = .active
            fx.wantsLayer = true
            fx.layer?.cornerRadius = Self.cornerRadius
            fx.layer?.cornerCurve = .continuous
            fx.layer?.masksToBounds = true
            addSubview(fx)
            fx.addSubview(host)
        }

        iconView.imageScaling = .scaleProportionallyUpOrDown
        nameLabel.lineBreakMode = .byTruncatingTail
        hintLabel.stringValue = "Drag to select   ·   ⌥ finer grid   ·   ⇧ keep open   ·   ⌘ + / − rows,  ⇧⌘ + / − columns"
        hintLabel.alignment = .center
        hintLabel.lineBreakMode = .byTruncatingTail
        sizeLabel.alignment = .right

        for v in [closeButton, iconView, nameLabel, sizeLabel, gearButton, gridView, hintLabel] as [NSView] {
            host.addSubview(v)
        }
    }
    required init?(coder: NSCoder) { fatalError() }

    // MARK: Content

    func configure(target: TargetWindow?, grid: GridSize) {
        if let t = target {
            iconView.image = t.icon
            iconView.isHidden = false
            nameLabel.stringValue = t.appName
            nameLabel.textColor = .labelColor
        } else {
            iconView.isHidden = true
            nameLabel.stringValue = "No window to move"
            nameLabel.textColor = .secondaryLabelColor
        }
        setGridLabel(grid)
    }

    func setGridLabel(_ g: GridSize) {
        sizeLabel.stringValue = "\(g.cols) × \(g.rows)"
    }

    // MARK: Layout

    override func layout() {
        super.layout()
        let w = bounds.width, h = bounds.height, p = Self.pad
        let headerY = h - Self.headerHeight // AppKit y-up: header sits at the top

        closeButton.frame = NSRect(x: p - 2, y: headerY + 11, width: 24, height: 24)
        iconView.frame = NSRect(x: closeButton.frame.maxX + 8, y: headerY + 12, width: 22, height: 22)
        gearButton.frame = NSRect(x: w - p - 22, y: headerY + 11, width: 24, height: 24)
        sizeLabel.frame = NSRect(x: gearButton.frame.minX - 70, y: headerY + 14, width: 64, height: 18)
        let nameX = iconView.isHidden ? closeButton.frame.maxX + 8 : iconView.frame.maxX + 8
        nameLabel.frame = NSRect(x: nameX, y: headerY + 14, width: max(0, sizeLabel.frame.minX - nameX - 8), height: 18)

        gridView.frame = NSRect(x: p, y: Self.footerHeight, width: w - p * 2, height: headerY - Self.footerHeight)
        hintLabel.frame = NSRect(x: p, y: 8, width: w - p * 2, height: 14)
    }

    // MARK: Factories

    private static func label(size: CGFloat, weight: NSFont.Weight, color: NSColor, mono: Bool = false) -> NSTextField {
        let l = NSTextField(labelWithString: "")
        l.font = mono ? .monospacedDigitSystemFont(ofSize: size, weight: weight) : .systemFont(ofSize: size, weight: weight)
        l.textColor = color
        l.isSelectable = false
        return l
    }

    private static func iconButton(_ symbol: String, _ tip: String) -> NSButton {
        let img = NSImage(systemSymbolName: symbol, accessibilityDescription: tip)?
            .withSymbolConfiguration(.init(pointSize: 12, weight: .semibold))
        let b = NSButton(image: img ?? NSImage(), target: nil, action: nil)
        b.isBordered = false
        b.contentTintColor = .secondaryLabelColor
        b.toolTip = tip
        b.focusRingType = .none
        return b
    }
}
