import AppKit
import Combine
import SwiftUI
import GridSnapCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let store = SettingsStore()
    private lazy var panel = PanelController(store: store)
    private var statusItem: NSStatusItem!
    private var prefsWindow: NSWindow?
    private var cancellables = Set<AnyCancellable>()
    private var hotKeysSuspended = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMainMenu()
        buildStatusItem()
        panel.onOpenPreferences = { [weak self] in self?.showPreferences() }

        // Re-register global hotkeys whenever any shortcut changes (not on unrelated setting edits).
        store.$value
            .map { s in [s.panelHotKey] + s.presets.map(\.hotKey) }
            .removeDuplicates()
            .sink { [weak self] _ in
                // @Published fires before the value lands; hop to the next runloop turn.
                DispatchQueue.main.async { self?.syncHotKeys() }
            }
            .store(in: &cancellables)

        NotificationCenter.default.addObserver(forName: .hotKeysSuspend, object: nil, queue: .main) { [weak self] _ in
            self?.hotKeysSuspended = true
            HotKeyCenter.shared.unregisterAll()
        }
        NotificationCenter.default.addObserver(forName: .hotKeysResume, object: nil, queue: .main) { [weak self] _ in
            self?.hotKeysSuspended = false
            self?.syncHotKeys()
        }

        if !WindowMover.isTrusted {
            WindowMover.requestTrust()
            showPreferences()
        }
    }

    /// Re-launching the app (Spotlight, Dock, `open -a`) shows the panel, exactly like Divvy.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        panel.show()
        return false
    }

    // MARK: Hotkeys

    private func syncHotKeys() {
        guard !hotKeysSuspended else { return }
        let center = HotKeyCenter.shared
        center.unregisterAll()
        let s = store.value
        if let hk = s.panelHotKey {
            center.register(hk) { [weak self] in self?.panel.toggle() }
        }
        for p in s.presets {
            guard let hk = p.hotKey else { continue }
            let id = p.id
            center.register(hk) { [weak self] in self?.apply(presetID: id) }
        }
    }

    /// Global saved shortcut: place the frontmost window without showing the panel.
    private func apply(presetID: UUID) {
        guard let p = store.value.presets.first(where: { $0.id == presetID }) else { return }
        guard WindowMover.isTrusted else { WindowMover.requestTrust(); return }
        guard let target = WindowMover.frontmostTarget(),
              let frame = target.frame,
              let screen = ScreenMath.screen(containing: frame) else { NSSound.beep(); return }
        let bounds = ScreenMath.visibleFrame(of: screen)
        let rect = GridGeometry.rect(for: p.selection, grid: p.grid, in: bounds, margins: store.value.margins)
        WindowMover.apply(rect, to: target, within: bounds)
    }

    // MARK: Status item

    private func buildStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let b = statusItem.button {
            b.image = NSImage(systemSymbolName: "rectangle.split.3x3", accessibilityDescription: "GridSnap")
                ?? NSImage(systemSymbolName: "square.grid.3x3", accessibilityDescription: "GridSnap")
            b.target = self
            b.action = #selector(statusClicked(_:))
            b.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
    }

    @objc private func statusClicked(_ sender: NSStatusBarButton) {
        let e = NSApp.currentEvent
        if e?.type == .rightMouseUp || e?.modifierFlags.contains(.control) == true {
            let menu = NSMenu()
            menu.addItem(withTitle: "Show Grid", action: #selector(showGrid), keyEquivalent: "").target = self
            menu.addItem(.separator())
            menu.addItem(withTitle: "Settings…", action: #selector(openPrefs), keyEquivalent: ",").target = self
            if !WindowMover.isTrusted {
                menu.addItem(withTitle: "Grant Accessibility Access…", action: #selector(grantAccess), keyEquivalent: "").target = self
            }
            menu.addItem(.separator())
            menu.addItem(withTitle: "Quit GridSnap", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
            statusItem.menu = menu
            statusItem.button?.performClick(nil)
            statusItem.menu = nil
        } else {
            panel.toggle()
        }
    }

    @objc private func showGrid() { panel.show() }
    @objc private func openPrefs() { showPreferences() }
    @objc private func grantAccess() {
        WindowMover.requestTrust()
        WindowMover.openAccessibilitySettings()
    }

    // MARK: Preferences window

    func showPreferences() {
        if prefsWindow == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: PreferencesView(store: store)))
            w.title = "GridSnap Settings"
            w.styleMask = [.titled, .closable, .miniaturizable]
            w.isReleasedWhenClosed = false
            w.center()
            prefsWindow = w
        }
        NSApp.activate()
        prefsWindow?.makeKeyAndOrderFront(nil)
    }

    // MARK: Menu (needed so ⌘C/⌘V/⌘W work in the settings window)

    private func buildMainMenu() {
        let main = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Settings…", action: #selector(openPrefs), keyEquivalent: ",").target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit GridSnap", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)

        let winItem = NSMenuItem()
        let win = NSMenu(title: "Window")
        win.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        winItem.submenu = win
        main.addItem(winItem)

        NSApp.mainMenu = main
    }
}
