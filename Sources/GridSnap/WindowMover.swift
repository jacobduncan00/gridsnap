import AppKit
import ApplicationServices

/// The window we are about to move.
struct TargetWindow {
    let pid: pid_t
    let element: AXUIElement
    let appName: String
    let icon: NSImage?

    var frame: CGRect? { WindowMover.frame(of: element) }
}

/// Moves and resizes other apps' windows through the Accessibility API.
enum WindowMover {
    static var isTrusted: Bool { AXIsProcessTrusted() }

    /// Shows the system prompt that sends the user to Privacy & Security → Accessibility.
    static func requestTrust() {
        let opts = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
    }

    static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: Finding the window

    /// The focused window of whichever app is frontmost (never ourselves).
    static func frontmostTarget() -> TargetWindow? {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        guard let front = NSWorkspace.shared.frontmostApplication, front.processIdentifier != ownPID else { return nil }

        // Some apps (Discord after a self-update/relaunch, for one) are reported by NSWorkspace with a
        // bogus pid (-1), which makes every AX call fail. Fall back to whoever owns the topmost window.
        var pid = front.processIdentifier
        var name = front.localizedName
        var icon = front.icon
        if pid <= 0 {
            guard let owner = topWindowOwner(excluding: ownPID) else { return nil }
            pid = owner.pid
            let running = NSRunningApplication(processIdentifier: pid)
            name = running?.localizedName ?? owner.name ?? name
            icon = running?.icon ?? icon
        }

        let axApp = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(axApp, 0.75)

        var element = findWindow(in: axApp)
        if element == nil {
            // Electron / Chromium apps (Discord, Slack, VS Code…) don't build their accessibility tree
            // until an assistive client asks for it. Flip the switch and give them a moment to react.
            AXUIElementSetAttributeValue(axApp, "AXManualAccessibility" as CFString, kCFBooleanTrue)
            for _ in 0..<5 {
                Thread.sleep(forTimeInterval: 0.05)
                if let found = findWindow(in: axApp) { element = found; break }
            }
        }
        guard let element else { return nil }
        return TargetWindow(pid: pid, element: element, appName: name ?? "Window", icon: icon)
    }

    /// Owner of the frontmost ordinary on-screen window that isn't ours.
    private static func topWindowOwner(excluding ownPID: pid_t) -> (pid: pid_t, name: String?)? {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return nil }
        for w in list {
            guard (w[kCGWindowLayer as String] as? Int) == 0,
                  (w[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let pid = w[kCGWindowOwnerPID as String] as? Int, pid_t(pid) != ownPID,
                  let b = w[kCGWindowBounds as String] as? [String: CGFloat],
                  (b["Width"] ?? 0) > 50, (b["Height"] ?? 0) > 50 else { continue }
            return (pid_t(pid), w[kCGWindowOwnerName as String] as? String)
        }
        return nil
    }

    private static func element(_ el: AXUIElement, _ attr: String) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, attr as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    /// Focused window → main window → first visible window in the app's window list.
    private static func findWindow(in axApp: AXUIElement) -> AXUIElement? {
        if let w = element(axApp, kAXFocusedWindowAttribute) { return w }
        if let w = element(axApp, kAXMainWindowAttribute) { return w }

        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axApp, kAXWindowsAttribute as CFString, &value) == .success,
              let windows = value as? [AXUIElement] else { return nil }
        // Electron windows sometimes report AXMinimized even when visible, so prefer non-minimized
        // windows but fall back to any window that has a frame.
        let usable = windows.filter { frame(of: $0) != nil }
        return usable.first { bool($0, kAXMinimizedAttribute) != true } ?? usable.first
    }

    // MARK: Reading / writing attributes

    static func frame(of el: AXUIElement) -> CGRect? {
        var posRef: CFTypeRef?, sizeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, kAXPositionAttribute as CFString, &posRef) == .success,
              AXUIElementCopyAttributeValue(el, kAXSizeAttribute as CFString, &sizeRef) == .success,
              let posRef, let sizeRef else { return nil }
        var p = CGPoint.zero, s = CGSize.zero
        guard AXValueGetValue(posRef as! AXValue, .cgPoint, &p),
              AXValueGetValue(sizeRef as! AXValue, .cgSize, &s) else { return nil }
        return CGRect(origin: p, size: s)
    }

    @discardableResult
    private static func setPosition(_ el: AXUIElement, _ p: CGPoint) -> Bool {
        var p = p
        guard let v = AXValueCreate(.cgPoint, &p) else { return false }
        return AXUIElementSetAttributeValue(el, kAXPositionAttribute as CFString, v) == .success
    }

    @discardableResult
    private static func setSize(_ el: AXUIElement, _ s: CGSize) -> Bool {
        var s = s
        guard let v = AXValueCreate(.cgSize, &s) else { return false }
        return AXUIElementSetAttributeValue(el, kAXSizeAttribute as CFString, v) == .success
    }

    private static func bool(_ el: AXUIElement, _ attr: String) -> Bool? {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, attr as CFString, &v) == .success, let v else { return nil }
        return (v as? Bool) ?? (v as? NSNumber)?.boolValue
    }

    // MARK: Applying a frame

    /// Moves `target` to `rect` (AX coordinates). `bounds` is the usable area of the destination
    /// screen, used to nudge windows that refuse to shrink (minimum sizes) back on-screen.
    @discardableResult
    static func apply(_ rect: CGRect, to target: TargetWindow, within bounds: CGRect) -> Bool {
        let el = target.element
        AXUIElementSetMessagingTimeout(el, 0.75)

        // Full-screen windows live in their own Space and can't be tiled.
        if bool(el, "AXFullScreen") == true { return false }

        // Apps with "enhanced UI" (VoiceOver, some automation tools) animate AX moves, which makes the
        // size/position/size dance below land in the wrong place. Switch it off for the duration.
        let axApp = AXUIElementCreateApplication(target.pid)
        let enhanced = bool(axApp, "AXEnhancedUserInterface") == true
        if enhanced { AXUIElementSetAttributeValue(axApp, "AXEnhancedUserInterface" as CFString, kCFBooleanFalse) }
        defer { if enhanced { AXUIElementSetAttributeValue(axApp, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue) } }

        // Size → position → size: the first size lets the window fit on the destination display when
        // moving across screens; the last one corrects any clamping done by the move.
        setSize(el, rect.size)
        let moved = setPosition(el, rect.origin)
        setSize(el, rect.size)

        // Windows with a minimum size may now overhang the screen; pull them back inside.
        if let actual = frame(of: el) {
            var origin = actual.origin
            if actual.maxX > bounds.maxX { origin.x = max(bounds.minX, bounds.maxX - actual.width) }
            if actual.maxY > bounds.maxY { origin.y = max(bounds.minY, bounds.maxY - actual.height) }
            if origin != actual.origin { setPosition(el, origin) }
        }
        return moved
    }
}
