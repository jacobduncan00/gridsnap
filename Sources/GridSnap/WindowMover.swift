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
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return nil }
        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(axApp, 0.75)
        for attr in [kAXFocusedWindowAttribute, kAXMainWindowAttribute] {
            var value: CFTypeRef?
            if AXUIElementCopyAttributeValue(axApp, attr as CFString, &value) == .success,
               let value, CFGetTypeID(value) == AXUIElementGetTypeID() {
                let element = value as! AXUIElement
                return TargetWindow(pid: app.processIdentifier, element: element,
                                    appName: app.localizedName ?? "Window", icon: app.icon)
            }
        }
        return nil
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
