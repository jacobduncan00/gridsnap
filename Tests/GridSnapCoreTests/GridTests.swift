import XCTest
@testable import GridSnapCore

final class GridTests: XCTestCase {
    let screen = CGRect(x: 0, y: 25, width: 1200, height: 775) // y-down, below the menu bar

    func testSelectionNormalizes() {
        let s = GridSelection(from: GridCell(col: 4, row: 3), to: GridCell(col: 1, row: 0))
        XCTAssertEqual(s, GridSelection(col0: 1, row0: 0, col1: 4, row1: 3))
        XCTAssertEqual(s.colSpan, 4)
        XCTAssertEqual(s.rowSpan, 4)
    }

    func testLeftHalfOfSixByTwo() {
        let sel = GridSelection(col0: 0, row0: 0, col1: 2, row1: 5)
        let r = GridGeometry.rect(for: sel, grid: GridSize(cols: 6, rows: 6), in: screen, margins: .none)
        XCTAssertEqual(r, CGRect(x: 0, y: 25, width: 600, height: 775))
    }

    func testFullScreen() {
        let g = GridSize(cols: 6, rows: 6)
        XCTAssertEqual(GridGeometry.rect(for: .full(g), grid: g, in: screen, margins: .none), screen)
    }

    func testRowZeroIsTop() {
        let g = GridSize(cols: 1, rows: 2)
        let top = GridGeometry.rect(for: GridSelection(col0: 0, row0: 0, col1: 0, row1: 0), grid: g, in: screen, margins: .none)
        let bottom = GridGeometry.rect(for: GridSelection(col0: 0, row0: 1, col1: 0, row1: 1), grid: g, in: screen, margins: .none)
        XCTAssertLessThan(top.minY, bottom.minY)
    }

    func testMarginsLeaveGapBetweenNeighbours() {
        let m = Margins(enabled: true, windowGap: 10, screenEdge: 20)
        let g = GridSize(cols: 2, rows: 1)
        let l = GridGeometry.rect(for: GridSelection(col0: 0, row0: 0, col1: 0, row1: 0), grid: g, in: screen, margins: m)
        let r = GridGeometry.rect(for: GridSelection(col0: 1, row0: 0, col1: 1, row1: 0), grid: g, in: screen, margins: m)
        XCTAssertEqual(l.minX, 20)
        XCTAssertEqual(r.maxX, 1180)
        XCTAssertEqual(r.minX - l.maxX, 10)
        XCTAssertEqual(l.minY, 45)
        XCTAssertEqual(l.maxY, 780)
    }

    func testSpanningTilesAbutWithOddSizes() {
        // 1001 px / 3 doesn't divide evenly; adjacent tiles must still meet exactly with no overlap.
        let b = CGRect(x: 0, y: 0, width: 1001, height: 300)
        let g = GridSize(cols: 3, rows: 1)
        let rects = (0..<3).map { GridGeometry.rect(for: GridSelection(col0: $0, row0: 0, col1: $0, row1: 0), grid: g, in: b, margins: .none) }
        XCTAssertEqual(rects[0].maxX, rects[1].minX)
        XCTAssertEqual(rects[1].maxX, rects[2].minX)
        XCTAssertEqual(rects[2].maxX, 1001)
    }

    func testCellHitTestingClamps() {
        let g = GridSize(cols: 6, rows: 6)
        let size = CGSize(width: 600, height: 600)
        XCTAssertEqual(GridGeometry.cell(at: CGPoint(x: 0, y: 0), in: size, grid: g), GridCell(col: 0, row: 0))
        XCTAssertEqual(GridGeometry.cell(at: CGPoint(x: 599, y: 599), in: size, grid: g), GridCell(col: 5, row: 5))
        XCTAssertEqual(GridGeometry.cell(at: CGPoint(x: -50, y: 9999), in: size, grid: g), GridCell(col: 0, row: 5))
        XCTAssertEqual(GridGeometry.cell(at: CGPoint(x: 250, y: 150), in: size, grid: g), GridCell(col: 2, row: 1))
    }

    func testGridSizeLimits() {
        XCTAssertEqual(GridSize(cols: 10, rows: 10).adding(cols: 1, rows: 1), GridSize(cols: 10, rows: 10))
        XCTAssertEqual(GridSize(cols: 1, rows: 1).adding(cols: -1, rows: -1), GridSize(cols: 1, rows: 1))
        XCTAssertEqual(GridSize(cols: 6, rows: 6).subdivided(), GridSize(cols: 12, rows: 12))
        XCTAssertEqual(GridSize(cols: 10, rows: 10).subdivided(), GridSize(cols: 20, rows: 20))
        XCTAssertEqual(GridSize(cols: 99, rows: 0), GridSize(cols: 20, rows: 1))
    }

    func testSelectionRescale() {
        let left = GridSelection(col0: 0, row0: 0, col1: 2, row1: 5)
        let r = left.rescaled(from: GridSize(cols: 6, rows: 6), to: GridSize(cols: 2, rows: 2))
        XCTAssertEqual(r, GridSelection(col0: 0, row0: 0, col1: 0, row1: 1))
        let up = GridSelection(col0: 1, row0: 1, col1: 1, row1: 1).rescaled(from: GridSize(cols: 2, rows: 2), to: GridSize(cols: 4, rows: 4))
        XCTAssertEqual(up, GridSelection(col0: 2, row0: 2, col1: 3, row1: 3))
    }

    func testHotKeyDisplay() {
        let k = HotKeySpec(keyCode: 49, modifiers: HotKeySpec.control | HotKeySpec.option | HotKeySpec.cmd | HotKeySpec.shift, label: "Space")
        XCTAssertEqual(k.displayString, "⌃⌥⇧⌘Space")
    }

    func testSettingsRoundTripAndTolerantDecode() throws {
        var s = AppSettings()
        s.panelHotKey = nil
        s.margins.enabled = true
        let data = try JSONEncoder().encode(s)
        let back = try JSONDecoder().decode(AppSettings.self, from: data)
        XCTAssertEqual(s, back)
        XCTAssertNil(back.panelHotKey, "a cleared hotkey must stay cleared")

        let partial = try JSONDecoder().decode(AppSettings.self, from: Data("{\"keepPanelOpen\":true}".utf8))
        XCTAssertTrue(partial.keepPanelOpen)
        XCTAssertEqual(partial.defaultGrid, GridSize(cols: 6, rows: 6))
        XCTAssertFalse(partial.presets.isEmpty)
    }

    func testDefaultPresetsHaveUniqueHotKeys() {
        let keys = Preset.defaults().compactMap(\.hotKey)
        XCTAssertEqual(Set(keys).count, keys.count)
        for p in Preset.defaults() {
            XCTAssertLessThan(p.selection.col1, p.grid.cols)
            XCTAssertLessThan(p.selection.row1, p.grid.rows)
        }
    }
}
