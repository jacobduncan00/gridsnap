import AppKit
import Carbon.HIToolbox
import GridSnapCore

extension Notification.Name {
    /// Posted while a shortcut is being recorded so registered hotkeys don't swallow the keystroke.
    static let hotKeysSuspend = Notification.Name("GridSnap.hotKeysSuspend")
    static let hotKeysResume = Notification.Name("GridSnap.hotKeysResume")
}

/// Global hotkeys via Carbon's `RegisterEventHotKey` — works without any extra permission.
final class HotKeyCenter {
    static let shared = HotKeyCenter()

    private var refs: [UInt32: EventHotKeyRef] = [:]
    private var handlers: [UInt32: () -> Void] = [:]
    private var nextID: UInt32 = 1
    private var handlerInstalled = false
    private static let signature: OSType = 0x4752_4453 // 'GRDS'

    private func installHandlerIfNeeded() {
        guard !handlerInstalled else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ -> OSStatus in
            var id = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                           EventParamType(typeEventHotKeyID), nil,
                                           MemoryLayout<EventHotKeyID>.size, nil, &id)
            if status == noErr { HotKeyCenter.shared.fire(id.id) }
            return noErr
        }, 1, &spec, nil, nil)
        handlerInstalled = true
    }

    /// Returns false if the system (or another app) already owns the combination.
    @discardableResult
    func register(_ spec: HotKeySpec, handler: @escaping () -> Void) -> Bool {
        installHandlerIfNeeded()
        let id = nextID
        nextID += 1
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(spec.keyCode, spec.modifiers,
                                         EventHotKeyID(signature: Self.signature, id: id),
                                         GetApplicationEventTarget(), 0, &ref)
        guard status == noErr, let ref else { return false }
        refs[id] = ref
        handlers[id] = handler
        return true
    }

    func unregisterAll() {
        for ref in refs.values { UnregisterEventHotKey(ref) }
        refs.removeAll()
        handlers.removeAll()
    }

    private func fire(_ id: UInt32) {
        DispatchQueue.main.async { [weak self] in self?.handlers[id]?() }
    }
}

extension HotKeySpec {
    /// Builds a spec from a key event. Requires ⌘, ⌃ or ⌥ — a bare letter or ⇧+letter would make a
    /// global hotkey that breaks typing.
    init?(event: NSEvent) {
        let f = event.modifierFlags
        var m: UInt32 = 0
        if f.contains(.command) { m |= HotKeySpec.cmd }
        if f.contains(.control) { m |= HotKeySpec.control }
        if f.contains(.option) { m |= HotKeySpec.option }
        if f.contains(.shift) { m |= HotKeySpec.shift }
        guard m & (HotKeySpec.cmd | HotKeySpec.control | HotKeySpec.option) != 0 else { return nil }
        let code = UInt32(event.keyCode)
        let label = HotKeySpec.specialKeyLabels[code]
            ?? (event.charactersIgnoringModifiers ?? "?").uppercased()
        self.init(keyCode: code, modifiers: m, label: label)
    }
}
