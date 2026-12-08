import AppKit
import GridSnapCore

/// One panel + preview overlay per connected display.
private final class ScreenPanel {
    let screen: NSScreen
    let panel: KeyablePanel
    let content: PanelContentView
    let preview: PreviewWindow

    init(screen: NSScreen) {
        self.screen = screen
        let visible = screen.visibleFrame
        let size = PanelContentView.panelSize(forScreenAspect: visible.height / max(visible.width, 1))
        let origin = NSPoint(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2)
        panel = KeyablePanel(contentRect: NSRect(origin: origin, size: size))
        content = PanelContentView(size: size)
        panel.contentView = content
        preview = PreviewWindow(screen: screen)
    }
}

/// Owns the Divvy-style panel lifecycle: show on every display, live preview while hovering/dragging,
/// commit to the Accessibility API, dismiss.
final class PanelController: NSObject {
    private let store: SettingsStore
    private var panels: [ScreenPanel] = []
    private var target: TargetWindow?
    private var grid = GridSize(cols: 6, rows: 6)
    private var monitors: [Any] = []
    private var observers: [NSObjectProtocol] = []
    private(set) var isVisible = false

    var onOpenPreferences: (() -> Void)?

    init(store: SettingsStore) {
        self.store = store
        super.init()
    }

    // MARK: Show / dismiss

    func toggle() { isVisible ? dismiss() : show() }

    func show() {
        guard !isVisible else { return }
        guard WindowMover.isTrusted else {
            WindowMover.requestTrust()
            onOpenPreferences?()
            return
        }

        target = WindowMover.frontmostTarget()
        if store.value.resetGridOnShow { grid = store.value.defaultGrid }
        isVisible = true

        let animated = store.value.animations
        let mouse = NSEvent.mouseLocation
        var keyPanel: ScreenPanel?

        for screen in NSScreen.screens {
            let sp = ScreenPanel(screen: screen)
            sp.preview.animated = animated
            sp.content.configure(target: target, grid: grid)
            sp.content.needsLayout = true

            let gv = sp.content.gridView
            gv.grid = grid
            gv.onSelectionChanged = { [weak self, weak sp] sel, g in
                guard let self, let sp else { return }
                self.updatePreview(sel, grid: g, on: sp)
            }
            gv.onCommit = { [weak self, weak sp] sel, g, shift in
                guard let self, let sp else { return }
                self.commit(sel, grid: g, on: sp, shiftHeld: shift)
            }
            gv.keyHandler = { [weak self] e in self?.handleKey(e) ?? false }

            sp.content.closeButton.target = self
            sp.content.closeButton.action = #selector(closeTapped)
            sp.content.gearButton.target = self
            sp.content.gearButton.action = #selector(gearTapped)

            sp.preview.orderFrontRegardless()
            sp.panel.alphaValue = animated ? 0 : 1
            sp.panel.orderFrontRegardless()
            panels.append(sp)
            if NSMouseInRect(mouse, screen.frame, false) { keyPanel = sp }
        }

        let first = keyPanel ?? panels.first
        first?.panel.makeKey()
        first?.panel.makeFirstResponder(first?.content.gridView)

        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.09
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                for sp in panels { sp.panel.animator().alphaValue = 1 }
            }
        }

        installMonitors()
        for sp in panels { sp.content.gridView.refreshFromPointer() }
    }

    func dismiss() {
        guard isVisible else { return }
        isVisible = false
        removeMonitors()

        let old = panels
        panels = []
        target = nil
        for sp in old { sp.preview.hide() }

        func finish() {
            for sp in old {
                sp.panel.orderOut(nil)
                sp.preview.orderOut(nil)
            }
        }
        if store.value.animations {
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.06
                for sp in old { sp.panel.animator().alphaValue = 0 }
            }, completionHandler: finish)
        } else {
            finish()
        }
    }

    // MARK: Interaction

    private func updatePreview(_ sel: GridSelection?, grid g: GridSize, on sp: ScreenPanel) {
        guard let sel, store.value.showPreview, target != nil else {
            sp.preview.hide()
            return
        }
        for other in panels where other !== sp { other.preview.hide() }
        sp.preview.show(rect(for: sel, grid: g, on: sp.screen))
    }

    private func rect(for sel: GridSelection, grid g: GridSize, on screen: NSScreen) -> CGRect {
        GridGeometry.rect(for: sel, grid: g, in: ScreenMath.visibleFrame(of: screen), margins: store.value.margins)
    }

    private func commit(_ sel: GridSelection, grid g: GridSize, on sp: ScreenPanel, shiftHeld: Bool) {
        guard let target else {
            NSSound.beep()
            return
        }
        WindowMover.apply(rect(for: sel, grid: g, on: sp.screen), to: target,
                          within: ScreenMath.visibleFrame(of: sp.screen))
        // Shift flips the "keep panel open" preference for this one placement (like Divvy).
        let keepOpen = store.value.keepPanelOpen != shiftHeld
        if !keepOpen { dismiss() }
    }

    private func adjustGrid(cols dc: Int, rows dr: Int) {
        let new = grid.adding(cols: dc, rows: dr)
        guard new != grid else { return }
        grid = new
        for sp in panels {
            sp.content.setGridLabel(new)
            sp.content.gridView.grid = new
        }
    }

    private func handleKey(_ e: NSEvent) -> Bool {
        let flags = e.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if e.type == .keyDown, e.keyCode == 53 { // Esc
            if panels.contains(where: { $0.content.gridView.cancelDrag() }) { return true }
            dismiss()
            return true
        }
        guard flags.contains(.command) else { return false }
        let shift = flags.contains(.shift)
        switch e.keyCode {
        case 24, 69: adjustGrid(cols: shift ? 1 : 0, rows: shift ? 0 : 1); return true   // ⌘+ / ⇧⌘+
        case 27, 78: adjustGrid(cols: shift ? -1 : 0, rows: shift ? 0 : -1); return true // ⌘− / ⇧⌘−
        default: return false
        }
    }

    @objc private func closeTapped() { dismiss() }

    @objc private func gearTapped() {
        dismiss()
        onOpenPreferences?()
    }

    // MARK: Dismissal triggers

    private func installMonitors() {
        // ⌥ is tracked across all panels so the grid subdivides even when the key panel is on another display.
        if let m = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged, handler: { [weak self] e in
            self?.flagsChanged(e.modifierFlags)
            return e
        }) { monitors.append(m) }

        // A click anywhere outside our panels dismisses (global monitors only see other apps' events).
        if let m = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown], handler: { [weak self] _ in
            self?.dismiss()
        }) { monitors.append(m) }

        // Switching apps (⌘Tab etc.) dismisses too.
        let o = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.dismiss() }
        observers.append(o)
    }

    private func removeMonitors() {
        for m in monitors { NSEvent.removeMonitor(m) }
        monitors.removeAll()
        for o in observers { NSWorkspace.shared.notificationCenter.removeObserver(o) }
        observers.removeAll()
    }

    private func flagsChanged(_ flags: NSEvent.ModifierFlags) {
        let sub = flags.contains(.option)
        for sp in panels { sp.content.gridView.subdivided = sub }
    }
}
