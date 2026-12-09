<div align="center">

<img src="docs/assets/icon.png" width="128" alt="GridSnap icon" />

# GridSnap

**A fast, glassy grid window manager for macOS.**
Pop up a grid, drag across the cells you want, and your window snaps right there.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-000000?logo=apple&logoColor=white)
![Swift 5.9+](https://img.shields.io/badge/Swift-5.9%2B-F05138?logo=swift&logoColor=white)
![Dependencies: none](https://img.shields.io/badge/dependencies-none-2ea44f)
![Menu bar app](https://img.shields.io/badge/app-menu%20bar-blue)

[Install](#install) · [Usage](#usage) · [Shortcuts](#saved-shortcuts) · [Settings](#settings) · [Development](#development)

<br />

<img src="docs/assets/hero.png" alt="GridSnap grid panel with a live preview of where the window will land" width="860" />

</div>

<br />

GridSnap is a native menu-bar window manager inspired by [Divvy](https://mizage.com/divvy/): a small grid
panel appears, you drag across the cells that should hold your window, and the active window snaps into that
region. It adds a live on-screen preview, multi-display support, and Rectangle-style global shortcuts for the
layouts you use all the time (halves, thirds, quarters, maximize).

## Features

- **Drag-to-snap grid.** Click and drag across any rectangle of cells. A translucent preview shows exactly where the window will land before you let go.
- **Global shortcuts.** Bind any region to a hotkey and place windows without opening the panel. Halves, thirds, and maximize are built in.
- **Multi-display.** A panel appears on every screen and mirrors that screen's aspect ratio. The window goes to the display whose panel you use.
- **Finer when you need it.** Hold <kbd>⌥</kbd> to double the grid resolution (up to 20×20), or resize it on the fly with <kbd>⌘</kbd><kbd>+</kbd>/<kbd>−</kbd>.
- **Margins.** Optional gaps between windows and around the screen edge.
- **Native and light.** Swift, AppKit, and SwiftUI with Liquid Glass on macOS 26. No dependencies, no Electron, no background services.

<div align="center">
<img src="docs/assets/snapped.png" alt="The window after snapping into the selected region" width="760" />
<br />
<sub>Release the mouse and the window snaps into the selection.</sub>
</div>

## Install

### Download

Grab the latest `GridSnap-x.y.z.dmg` from the [Releases page](https://github.com/jacobduncan00/gridsnap/releases/latest)
(universal: Apple silicon and Intel), open it, and drag **GridSnap** onto **Applications**.

The app isn't notarized, so macOS blocks the first launch: right-click **GridSnap** and choose **Open**, or run
`xattr -dr com.apple.quarantine /Applications/GridSnap.app`. Each release also ships a `.sha256` checksum.

### Build from source

You can also build it yourself. You need macOS 14+ and the Xcode command-line tools (`xcode-select --install`).

```bash
git clone https://github.com/jacobduncan00/gridsnap.git
cd gridsnap

scripts/setup-signing.sh        # one-time, recommended (see below)
scripts/make-dmg.sh             # builds build/GridSnap.dmg
```

Open `build/GridSnap.dmg` and drag **GridSnap** onto **Applications**, the standard macOS way:

<div align="center">
<img src="docs/assets/dmg.png" alt="The GridSnap installer window: drag the app onto the Applications folder" width="560" />
</div>

Prefer one step? `scripts/build-app.sh --install` builds the app, copies it to `/Applications`, and launches it.

The first launch asks for **Accessibility** access
(System Settings → Privacy & Security → Accessibility). GridSnap needs it to move other apps' windows.

> [!TIP]
> Run `scripts/setup-signing.sh` once before your first build. It creates a local self-signed identity in
> `~/.gridsnap` (not your login keychain), so rebuilds keep the same code identity and macOS keeps your
> Accessibility grant. Without it, builds are ad-hoc signed and the grant resets on every rebuild.
> Undo it any time with `rm -rf ~/.gridsnap`.

> [!NOTE]
> The DMG is signed with your local identity, not an Apple Developer ID, so it isn't notarized. If you copy
> it to another Mac, macOS will block the first launch; right-click the app and choose **Open** to allow it.

## Releasing

Versions follow [semver](https://semver.org) and live in the `VERSION` file. To publish a release:

```bash
scripts/release.sh 1.1.0        # runs tests, bumps VERSION, commits, tags v1.1.0, pushes
```

Pushing the tag triggers the **Release** workflow, which builds a universal DMG and attaches it (plus a
checksum) to a new GitHub Release with auto-generated notes.

## Usage

Open the grid with <kbd>⌃</kbd><kbd>⌥</kbd><kbd>Space</kbd> (changeable), by clicking the menu-bar icon, or by
re-launching the app. Then drag across the cells you want.

| Action | How |
|---|---|
| Open the grid | <kbd>⌃⌥Space</kbd>, click the menu-bar icon, or re-launch the app |
| Place a window | Click-drag across cells. A live preview shows as you drag. |
| Cancel | <kbd>Esc</kbd> (cancels the drag, otherwise closes the panel) |
| Keep the panel open | Hold <kbd>⇧</kbd> while releasing, or enable it in Settings |
| Finer grid | Hold <kbd>⌥</kbd> (doubles the grid, up to 20×20) |
| Rows / columns | <kbd>⌘+</kbd> / <kbd>⌘−</kbd> for rows, <kbd>⇧⌘+</kbd> / <kbd>⇧⌘−</kbd> for columns (1–10) |
| Menu | Right-click (or <kbd>⌃</kbd>-click) the menu-bar icon |

### Saved shortcuts

Shortcuts are global and act on the frontmost window's current display, with no panel needed.
Defaults (all editable in **Settings → Shortcuts**):

| Layout | Shortcut |
|---|---|
| Left / Right / Top / Bottom half | <kbd>⌃⌥←</kbd> <kbd>⌃⌥→</kbd> <kbd>⌃⌥↑</kbd> <kbd>⌃⌥↓</kbd> |
| Maximize | <kbd>⌃⌥↩</kbd> |
| First / Center / Last third | <kbd>⌃⌥D</kbd> <kbd>⌃⌥F</kbd> <kbd>⌃⌥G</kbd> |
| Quarters | Unbound by default, so assign your own |

Need a custom layout? Add a shortcut, draw the area on a grid, and record a key.

## Settings

<table>
  <tr>
    <td align="center" width="33%"><img src="docs/assets/settings-general.png" alt="General settings" /><br /><sub><b>General</b><br />Hotkey, launch at login, default grid</sub></td>
    <td align="center" width="33%"><img src="docs/assets/settings-appearance.png" alt="Appearance settings" /><br /><sub><b>Appearance</b><br />Live preview, animations, margins</sub></td>
    <td align="center" width="33%"><img src="docs/assets/settings-shortcuts.png" alt="Shortcuts settings" /><br /><sub><b>Shortcuts</b><br />Global layouts and custom regions</sub></td>
  </tr>
</table>

## Development

```bash
swift build               # debug build
swift test                # grid math and settings unit tests
scripts/build-app.sh      # release build into build/GridSnap.app
scripts/make-dmg.sh       # installer disk image (build/GridSnap.dmg)
```

Windows are moved through the Accessibility API, and global hotkeys use Carbon `RegisterEventHotKey`, which
needs no extra permission.

### Project layout

```
Sources/
├── GridSnapCore/        Pure, tested logic: grid, selection, geometry, presets, settings model
└── GridSnap/            The app
    ├── PanelController    panel lifecycle, one panel + preview per display
    ├── GridView           drag selection and rendering
    ├── PreviewWindow      on-screen live preview overlay
    ├── WindowMover        Accessibility (AX) window placement
    ├── HotKeyCenter       global hotkey registration
    └── PreferencesView    SwiftUI settings
Tests/GridSnapCoreTests/   unit tests for GridSnapCore
scripts/                   build-app.sh, make-dmg.sh, setup-signing.sh, make-icon.swift
```

## Acknowledgements

GridSnap is inspired by [Divvy](https://mizage.com/divvy/) (the drag-across-a-grid interaction) and
[Rectangle](https://rectangleapp.com/) (fixed shortcuts for common layouts).
