import CoreGraphics
import Foundation

/// A single cell in a grid (row 0 is the TOP row).
public struct GridCell: Equatable, Hashable, Codable {
    public var col: Int
    public var row: Int
    public init(col: Int, row: Int) { self.col = col; self.row = row }
}

/// Grid dimensions. The user-facing range is 1...10; Option-subdivision doubles it up to 20.
public struct GridSize: Equatable, Hashable, Codable {
    public static let userRange = 1...10
    public static let hardMax = 20

    public let cols: Int
    public let rows: Int

    public init(cols: Int, rows: Int) {
        self.cols = min(max(cols, 1), Self.hardMax)
        self.rows = min(max(rows, 1), Self.hardMax)
    }

    /// Doubles both axes (capped at 20) — what holding ⌥ does in the panel.
    public func subdivided() -> GridSize { GridSize(cols: cols * 2, rows: rows * 2) }

    /// Adds/removes rows or columns, clamped to the user range.
    public func adding(cols dc: Int = 0, rows dr: Int = 0) -> GridSize {
        let r = Self.userRange
        return GridSize(cols: min(max(cols + dc, r.lowerBound), r.upperBound),
                        rows: min(max(rows + dr, r.lowerBound), r.upperBound))
    }
}

/// An inclusive, normalized rectangle of cells.
public struct GridSelection: Equatable, Hashable, Codable {
    public let col0: Int
    public let row0: Int
    public let col1: Int
    public let row1: Int

    public init(col0: Int, row0: Int, col1: Int, row1: Int) {
        self.col0 = min(col0, col1)
        self.col1 = max(col0, col1)
        self.row0 = min(row0, row1)
        self.row1 = max(row0, row1)
    }

    public init(from a: GridCell, to b: GridCell) {
        self.init(col0: a.col, row0: a.row, col1: b.col, row1: b.row)
    }

    public init(cell: GridCell) { self.init(from: cell, to: cell) }

    public static func full(_ g: GridSize) -> GridSelection {
        GridSelection(col0: 0, row0: 0, col1: g.cols - 1, row1: g.rows - 1)
    }

    public var colSpan: Int { col1 - col0 + 1 }
    public var rowSpan: Int { row1 - row0 + 1 }

    public func contains(col: Int, row: Int) -> Bool {
        col >= col0 && col <= col1 && row >= row0 && row <= row1
    }

    public func clamped(to g: GridSize) -> GridSelection {
        GridSelection(col0: min(col0, g.cols - 1), row0: min(row0, g.rows - 1),
                      col1: min(col1, g.cols - 1), row1: min(row1, g.rows - 1))
    }

    /// Re-expresses the selection proportionally when the grid changes (e.g. 6×6 → 4×4).
    public func rescaled(from old: GridSize, to new: GridSize) -> GridSelection {
        func lo(_ v: Int, _ o: Int, _ n: Int) -> Int { Int((Double(v) / Double(o) * Double(n)).rounded(.down)) }
        func hi(_ v: Int, _ o: Int, _ n: Int) -> Int { Int((Double(v + 1) / Double(o) * Double(n)).rounded(.up)) - 1 }
        let c0 = lo(col0, old.cols, new.cols), r0 = lo(row0, old.rows, new.rows)
        let c1 = max(c0, hi(col1, old.cols, new.cols)), r1 = max(r0, hi(row1, old.rows, new.rows))
        return GridSelection(col0: c0, row0: r0, col1: c1, row1: r1).clamped(to: new)
    }
}

/// Spacing applied when computing the final window rectangle.
public struct Margins: Equatable, Codable {
    public var enabled: Bool
    public var windowGap: Double
    public var screenEdge: Double

    public init(enabled: Bool = false, windowGap: Double = 10, screenEdge: Double = 10) {
        self.enabled = enabled
        self.windowGap = windowGap
        self.screenEdge = screenEdge
    }

    public static let none = Margins(enabled: false, windowGap: 0, screenEdge: 0)
}

public enum GridGeometry {
    /// The rectangle a selection occupies inside `bounds`.
    ///
    /// Everything is in a single y-down coordinate space (the same one the Accessibility API uses),
    /// so row 0 is the top. Edges are rounded individually so neighbouring tiles abut exactly.
    public static func rect(for sel: GridSelection, grid: GridSize, in bounds: CGRect, margins: Margins) -> CGRect {
        let gap = margins.enabled ? CGFloat(margins.windowGap) : 0
        let edge = margins.enabled ? CGFloat(margins.screenEdge) : 0
        let inner = bounds.insetBy(dx: edge, dy: edge)
        let cols = CGFloat(grid.cols), rows = CGFloat(grid.rows)
        let cw = (inner.width - gap * (cols - 1)) / cols
        let ch = (inner.height - gap * (rows - 1)) / rows

        let x0 = inner.minX + CGFloat(sel.col0) * (cw + gap)
        let y0 = inner.minY + CGFloat(sel.row0) * (ch + gap)
        let x1 = x0 + CGFloat(sel.colSpan) * cw + CGFloat(sel.colSpan - 1) * gap
        let y1 = y0 + CGFloat(sel.rowSpan) * ch + CGFloat(sel.rowSpan - 1) * gap

        let rx0 = x0.rounded(), ry0 = y0.rounded()
        return CGRect(x: rx0, y: ry0, width: x1.rounded() - rx0, height: y1.rounded() - ry0)
    }

    /// Maps a point inside a view of `size` (y-down) to a grid cell, clamping to the edges.
    public static func cell(at p: CGPoint, in size: CGSize, grid: GridSize) -> GridCell {
        guard size.width > 0, size.height > 0 else { return GridCell(col: 0, row: 0) }
        let c = Int((p.x / size.width * CGFloat(grid.cols)).rounded(.down))
        let r = Int((p.y / size.height * CGFloat(grid.rows)).rounded(.down))
        return GridCell(col: min(max(c, 0), grid.cols - 1), row: min(max(r, 0), grid.rows - 1))
    }
}
