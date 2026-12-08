# GridSnap

A native macOS menu-bar window manager that behaves like [Divvy](https://mizage.com/divvy/) — pop up a grid,
drag across the cells you want, and the active window snaps there — with a faster, glassier UI and
Rectangle-style fixed shortcuts for halves/thirds.

Swift 6 / AppKit (panel, grid, preview) + SwiftUI (settings), no dependencies. Windows are moved through the
Accessibility API; global hotkeys use Carbon `RegisterEventHotKey` (no extra permission).

## Build & install

    scripts/build-app.sh --install     # builds build/GridSnap.app, copies to /Applications, launches it
    swift test                         # grid math / settings unit tests

First launch asks for **Accessibility** access (System Settings → Privacy & Security → Accessibility).
Run `scripts/setup-signing.sh` once (creates a local self-signed identity in `~/.gridsnap`, not your login keychain)
so rebuilds keep the same code identity and macOS keeps the grant. Without it, builds are ad-hoc signed and the grant resets every rebuild.

## Using it

| Action | How |
|---|---|
| Open the grid | **⌃⌥Space** (changeable), click the menu-bar icon, or re-launch the app |
| Place window | Click-drag across cells; a live preview shows on screen as you drag |
| Cancel | **Esc** (during a drag cancels the drag; otherwise closes the panel) |
| Keep panel open | Hold **⇧** while releasing (or enable in Settings) |
| Finer grid | Hold **⌥** (doubles the grid, up to 20×20) |
| Rows / columns | **⌘+ / ⌘−** rows, **⇧⌘+ / ⇧⌘−** columns (1–10) |
| Menu | Right-click (or ⌃-click) the menu-bar icon |

A panel appears on every display; pick the target display by using its panel. The grid mirrors each
screen's aspect ratio.

### Saved shortcuts (global, no panel)
Defaults (Settings → Shortcuts, all editable): **⌃⌥←/→/↑/↓** halves, **⌃⌥↩** maximize, **⌃⌥D/F/G** thirds,
plus unbound quarters. Add your own by drawing the area on a grid and recording a key.
They act on the window's current display.

### Settings
Default grid size, launch at login, margins (gap between windows + screen edge), preview and animation toggles.

## Layout

- `Sources/GridSnapCore` — grid/selection/geometry, presets, settings model (pure, tested)
- `Sources/GridSnap` — app: `PanelController`, `GridView`, `PreviewWindow`, `WindowMover` (AX), `HotKeyCenter`, SwiftUI prefs
