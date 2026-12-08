import AppKit
import GridSnapCore

/// The interactive grid. Used both in the floating panel (hover + drag, live preview) and in the
/// preset editor (`persistsSelection`, no subdivision).
final class GridView: NSView {
    // MARK: Configuration
    var grid = GridSize(cols: 6, rows: 6) {
        didSet {
            guard grid != oldValue else { return }
            gridDidChange()
        }
    }
    /// Held ⌥: double the grid for finer placement.
    var subdivided = false {
        didSet {
            guard subdivided != oldValue, allowsSubdivision else { return }
            gridDidChange()
        }
    }
    var allowsSubdivision = true
    /// Editor mode: the selection stays until changed; hover does nothing.
    var persistsSelection = false

    var effectiveGrid: GridSize { subdivided && allowsSubdivision ? grid.subdivided() : grid }

    /// The highlighted cells. Setting this directly (e.g. from SwiftUI) does not fire callbacks.
    var selection: GridSelection? {
        didSet { if selection != oldValue { needsDisplay = true } }
    }

    // MARK: Callbacks
    /// Fired as the hover/drag selection changes (nil when the pointer leaves).
    var onSelectionChanged: ((GridSelection?, GridSize) -> Void)?
    /// Fired on mouse-up with a final selection. Bool = shift held.
    var onCommit: ((GridSelection, GridSize, Bool) -> Void)?
    /// Return true if the key event was handled.
    var keyHandler: ((NSEvent) -> Bool)?

    // MARK: State
    private var dragStart: CGPoint?
    private var dragCurrent: CGPoint?
    var isDragging: Bool { dragStart != nil }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var isOpaque: Bool { false }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.drawsAsynchronously = true
    }
    required init?(coder: NSCoder) { fatalError() }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for a in trackingAreas { removeTrackingArea(a) }
        addTrackingArea(NSTrackingArea(rect: .zero,
                                       options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        let g = effectiveGrid
        let cw = bounds.width / CGFloat(g.cols)
        let ch = bounds.height / CGFloat(g.rows)
        let inset: CGFloat = g.cols > 10 || g.rows > 10 ? 1 : 1.5
        let radius = min(cw, ch) > 26 ? 6 : 3

        let idle = NSColor.labelColor.withAlphaComponent(0.085)
        let active = NSColor.controlAccentColor.withAlphaComponent(0.9)

        for r in 0..<g.rows {
            for c in 0..<g.cols {
                let rect = NSRect(x: CGFloat(c) * cw, y: CGFloat(r) * ch, width: cw, height: ch)
                    .insetBy(dx: inset, dy: inset)
                guard rect.intersects(dirtyRect) else { continue }
                let on = selection?.contains(col: c, row: r) ?? false
                (on ? active : idle).setFill()
                NSBezierPath(roundedRect: rect, xRadius: CGFloat(radius), yRadius: CGFloat(radius)).fill()
            }
        }
    }

    // MARK: Mouse

    private func point(_ e: NSEvent) -> CGPoint { convert(e.locationInWindow, from: nil) }

    private func cell(at p: CGPoint) -> GridCell {
        GridGeometry.cell(at: p, in: bounds.size, grid: effectiveGrid)
    }

    private func dragSelection() -> GridSelection? {
        guard let s = dragStart, let c = dragCurrent else { return nil }
        return GridSelection(from: cell(at: s), to: cell(at: c))
    }

    private func userSet(_ s: GridSelection?) {
        selection = s
        onSelectionChanged?(s, effectiveGrid)
    }

    private func syncModifiers(_ flags: NSEvent.ModifierFlags) {
        if allowsSubdivision { subdivided = flags.contains(.option) }
    }

    override func mouseMoved(with e: NSEvent) {
        syncModifiers(e.modifierFlags)
        guard !persistsSelection, dragStart == nil else { return }
        userSet(GridSelection(cell: cell(at: point(e))))
    }

    override func mouseExited(with e: NSEvent) {
        guard !persistsSelection, dragStart == nil else { return }
        userSet(nil)
    }

    override func mouseDown(with e: NSEvent) {
        window?.makeFirstResponder(self)
        syncModifiers(e.modifierFlags)
        let p = point(e)
        dragStart = p
        dragCurrent = p
        userSet(dragSelection())
    }

    override func mouseDragged(with e: NSEvent) {
        guard dragStart != nil else { return }
        syncModifiers(e.modifierFlags)
        dragCurrent = point(e)
        let s = dragSelection()
        if s != selection { userSet(s) }
    }

    override func mouseUp(with e: NSEvent) {
        guard dragStart != nil else { return }
        dragCurrent = point(e)
        let sel = dragSelection()
        dragStart = nil
        dragCurrent = nil
        guard let sel else { return }
        selection = sel
        onCommit?(sel, effectiveGrid, e.modifierFlags.contains(.shift))
    }

    /// Esc during a drag cancels the selection instead of closing the panel (like Divvy).
    @discardableResult
    func cancelDrag() -> Bool {
        guard dragStart != nil else { return false }
        dragStart = nil
        dragCurrent = nil
        userSet(nil)
        return true
    }

    // MARK: Keyboard / modifiers

    override func keyDown(with e: NSEvent) {
        if keyHandler?(e) == true { return }
        super.keyDown(with: e)
    }

    override func performKeyEquivalent(with e: NSEvent) -> Bool {
        keyHandler?(e) ?? false
    }

    /// Re-evaluates what's under the pointer after a grid/subdivision change.
    func refreshFromPointer() {
        if dragStart != nil {
            let s = dragSelection()
            if s != selection { userSet(s) }
            return
        }
        guard !persistsSelection, let w = window else { return }
        let p = convert(w.mouseLocationOutsideOfEventStream, from: nil)
        if bounds.contains(p) { userSet(GridSelection(cell: cell(at: p))) } else { userSet(nil) }
    }

    private func gridDidChange() {
        if persistsSelection {
            selection = selection?.clamped(to: effectiveGrid)
        } else {
            refreshFromPointer()
        }
        needsDisplay = true
    }
}
