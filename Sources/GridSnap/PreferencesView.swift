import AppKit
import ServiceManagement
import SwiftUI
import GridSnapCore

// MARK: - Root

struct PreferencesView: View {
    @ObservedObject var store: SettingsStore

    var body: some View {
        TabView {
            GeneralTab(store: store)
                .tabItem { Label("General", systemImage: "gearshape") }
            AppearanceTab(store: store)
                .tabItem { Label("Appearance", systemImage: "paintbrush") }
            ShortcutsTab(store: store)
                .tabItem { Label("Shortcuts", systemImage: "keyboard") }
        }
        .frame(width: 560, height: 470)
    }
}

// MARK: - General

private struct GeneralTab: View {
    @ObservedObject var store: SettingsStore
    @State private var trusted = WindowMover.isTrusted
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        Form {
            Section("Activation") {
                LabeledContent("Show grid") { KeyRecorder(hotKey: $store.value.panelHotKey) }
                Toggle("Launch at login", isOn: Binding(
                    get: { launchAtLogin },
                    set: { setLaunchAtLogin($0) }
                ))
                if let loginError { Text(loginError).font(.caption).foregroundStyle(.red) }
            }

            Section("Grid") {
                Stepper("Columns: \(store.value.defaultGrid.cols)", value: Binding(
                    get: { store.value.defaultGrid.cols },
                    set: { store.value.defaultGrid = GridSize(cols: $0, rows: store.value.defaultGrid.rows) }
                ), in: GridSize.userRange)
                Stepper("Rows: \(store.value.defaultGrid.rows)", value: Binding(
                    get: { store.value.defaultGrid.rows },
                    set: { store.value.defaultGrid = GridSize(cols: store.value.defaultGrid.cols, rows: $0) }
                ), in: GridSize.userRange)
                Toggle("Start from this size every time the panel opens", isOn: $store.value.resetGridOnShow)
                Toggle("Keep panel open after placing a window", isOn: $store.value.keepPanelOpen)
            }

            Section("Permissions") {
                HStack {
                    Image(systemName: trusted ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(trusted ? .green : .orange)
                    Text(trusted ? "Accessibility access granted" : "Accessibility access is required to move windows")
                    Spacer()
                    if !trusted {
                        Button("Open Settings…") {
                            WindowMover.requestTrust()
                            WindowMover.openAccessibilitySettings()
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            trusted = WindowMover.isTrusted
        }
    }

    private func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = "Couldn't change login item: \(error.localizedDescription)"
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}

// MARK: - Appearance

private struct AppearanceTab: View {
    @ObservedObject var store: SettingsStore

    var body: some View {
        Form {
            Section("Panel") {
                Toggle("Show live preview on screen while selecting", isOn: $store.value.showPreview)
                Toggle("Animations", isOn: $store.value.animations)
            }
            Section("Margins") {
                Toggle("Add space around placed windows", isOn: $store.value.margins.enabled)
                LabeledContent("Between windows") {
                    HStack {
                        Slider(value: $store.value.margins.windowGap, in: 0...100, step: 1)
                        Text("\(Int(store.value.margins.windowGap)) px").monospacedDigit().frame(width: 52, alignment: .trailing)
                    }
                }
                .disabled(!store.value.margins.enabled)
                LabeledContent("Around screen edges") {
                    HStack {
                        Slider(value: $store.value.margins.screenEdge, in: 0...100, step: 1)
                        Text("\(Int(store.value.margins.screenEdge)) px").monospacedDigit().frame(width: 52, alignment: .trailing)
                    }
                }
                .disabled(!store.value.margins.enabled)
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Shortcuts

private struct ShortcutsTab: View {
    @ObservedObject var store: SettingsStore
    @State private var editing: EditingPreset?

    private struct EditingPreset: Identifiable {
        var preset: Preset
        var isNew: Bool
        var id: UUID { preset.id }
    }

    var body: some View {
        VStack(spacing: 0) {
            List {
                ForEach(store.value.presets) { preset in
                    HStack(spacing: 12) {
                        PresetThumbnail(preset: preset)
                        Text(preset.name)
                        Spacer()
                        Text(preset.hotKey?.displayString ?? "—")
                            .font(.system(.body, design: .rounded).monospaced())
                            .foregroundStyle(.secondary)
                        Button { editing = EditingPreset(preset: preset, isNew: false) } label: {
                            Image(systemName: "pencil")
                        }.buttonStyle(.borderless)
                        Button { store.value.presets.removeAll { $0.id == preset.id } } label: {
                            Image(systemName: "trash")
                        }.buttonStyle(.borderless)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { editing = EditingPreset(preset: preset, isNew: false) }
                }
            }
            .listStyle(.inset)

            Divider()
            HStack {
                Button {
                    let p = Preset(name: "New Layout", hotKey: nil, grid: GridSize(cols: 6, rows: 6),
                                   selection: GridSelection(col0: 0, row0: 0, col1: 2, row1: 5))
                    editing = EditingPreset(preset: p, isNew: true)
                } label: { Label("Add Shortcut", systemImage: "plus") }
                Spacer()
                Button("Restore Defaults") { store.value.presets = Preset.defaults() }
            }
            .padding(12)
        }
        .sheet(item: $editing) { item in
            PresetEditor(preset: item.preset, onSave: { saved in
                if let i = store.value.presets.firstIndex(where: { $0.id == saved.id }) {
                    store.value.presets[i] = saved
                } else {
                    store.value.presets.append(saved)
                }
                editing = nil
            }, onCancel: { editing = nil })
        }
    }
}

private struct PresetThumbnail: View {
    let preset: Preset

    var body: some View {
        Canvas { ctx, size in
            let screen = CGRect(origin: .zero, size: size).insetBy(dx: 1, dy: 1)
            ctx.stroke(Path(roundedRect: screen, cornerRadius: 3), with: .color(.secondary.opacity(0.5)), lineWidth: 1)
            let r = GridGeometry.rect(for: preset.selection, grid: preset.grid, in: screen.insetBy(dx: 2, dy: 2), margins: .none)
            ctx.fill(Path(roundedRect: r, cornerRadius: 1.5), with: .color(.accentColor))
        }
        .frame(width: 40, height: 26)
    }
}

private struct PresetEditor: View {
    @State var preset: Preset
    var onSave: (Preset) -> Void
    var onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Shortcut").font(.headline)
            TextField("Name", text: $preset.name)
            LabeledContent("Key") { KeyRecorder(hotKey: $preset.hotKey) }

            HStack(spacing: 20) {
                Stepper("Columns: \(preset.grid.cols)", value: Binding(
                    get: { preset.grid.cols },
                    set: { resize(GridSize(cols: $0, rows: preset.grid.rows)) }
                ), in: GridSize.userRange)
                Stepper("Rows: \(preset.grid.rows)", value: Binding(
                    get: { preset.grid.rows },
                    set: { resize(GridSize(cols: preset.grid.cols, rows: $0)) }
                ), in: GridSize.userRange)
            }

            Text("Drag to choose the area this shortcut fills").font(.caption).foregroundStyle(.secondary)
            GridPicker(grid: preset.grid, selection: $preset.selection)
                .frame(width: 340, height: 210)
                .frame(maxWidth: .infinity)

            HStack {
                Spacer()
                Button("Cancel", action: onCancel).keyboardShortcut(.cancelAction)
                Button("Save") { onSave(preset) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(preset.name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 400)
    }

    private func resize(_ new: GridSize) {
        preset.selection = preset.selection.rescaled(from: preset.grid, to: new)
        preset.grid = new
    }
}

/// SwiftUI wrapper around the same `GridView` the panel uses.
private struct GridPicker: NSViewRepresentable {
    var grid: GridSize
    @Binding var selection: GridSelection

    func makeNSView(context: Context) -> GridView {
        let v = GridView()
        v.persistsSelection = true
        v.allowsSubdivision = false
        return v
    }

    func updateNSView(_ v: GridView, context: Context) {
        v.grid = grid
        v.selection = selection
        v.onSelectionChanged = { sel, _ in if let sel { selection = sel } }
        v.onCommit = { sel, _, _ in selection = sel }
    }
}

// MARK: - Shortcut recorder

struct KeyRecorder: View {
    @Binding var hotKey: HotKeySpec?
    @State private var recording = false
    @State private var monitor: Any?

    var body: some View {
        HStack(spacing: 6) {
            Button(action: { recording ? stop() : start() }) {
                Text(recording ? "Press shortcut…" : (hotKey?.displayString ?? "Click to record"))
                    .font(.system(.body, design: .rounded).monospaced())
                    .frame(minWidth: 130)
            }
            if hotKey != nil, !recording {
                Button { hotKey = nil } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                    .help("Clear shortcut")
            }
        }
        .onDisappear { stop() }
    }

    private func start() {
        recording = true
        NotificationCenter.default.post(name: .hotKeysSuspend, object: nil)
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            if e.keyCode == 53 { stop(); return nil }                // Esc cancels
            if let spec = HotKeySpec(event: e) { hotKey = spec; stop() } else { NSSound.beep() }
            return nil
        }
    }

    private func stop() {
        guard recording else { return }
        recording = false
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        NotificationCenter.default.post(name: .hotKeysResume, object: nil)
    }
}
