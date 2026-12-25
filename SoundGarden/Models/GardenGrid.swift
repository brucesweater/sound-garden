import CoreGraphics

/// Maps between screen points and garden cells.
///
/// Taps snap to a cell, but the grid is never drawn — the player should feel
/// they are placing flowers freely, not filling in a spreadsheet. Row 0 is
/// always the lowest pitch and sits at the bottom of the screen, whichever way
/// the host framework's y axis happens to run.
struct GardenGrid {

    /// SwiftUI and UIKit put the origin at the top-left; SpriteKit puts it at
    /// the bottom-left. The grid is asked which one it is talking to rather than
    /// leaving each caller to remember the flip.
    enum YAxis {
        case downward   // SwiftUI, UIKit
        case upward     // SpriteKit
    }

    /// Margins kept clear of the garden. Bells hang *below* their attachment
    /// point, so without a bottom margin the lowest row is cut off by the screen
    /// edge; the trailing margin reserves room for the species strip in Phase 4.
    struct Insets {
        var top: CGFloat = 0
        var bottom: CGFloat = 0
        var leading: CGFloat = 0
        var trailing: CGFloat = 0

        static let zero = Insets()
    }

    var columns: Int = Scale.columnCount
    var rows: Int = Scale.rowCount
    var size: CGSize
    var yAxis: YAxis = .downward
    var insets: Insets = .zero

    private var usableWidth: CGFloat { max(size.width - insets.leading - insets.trailing, 1) }
    private var usableHeight: CGFloat { max(size.height - insets.top - insets.bottom, 1) }

    /// The cell a touch lands in, clamped to the garden.
    func cell(at point: CGPoint) -> (column: Int, row: Int) {
        let fx = (point.x - insets.leading) / usableWidth
        let yFromBottom = (yAxis == .downward ? max(size.height, 1) - point.y : point.y) - insets.bottom
        let fy = yFromBottom / usableHeight

        let column = clamp(Int(floor(fx * CGFloat(columns))), 0, columns - 1)
        let row = clamp(Int(floor(fy * CGFloat(rows))), 0, rows - 1)
        return (column, row)
    }

    /// The centre of a cell.
    func point(column: Int, row: Int) -> CGPoint {
        let x = insets.leading + (CGFloat(column) + 0.5) / CGFloat(columns) * usableWidth
        let yFromBottom = insets.bottom + (CGFloat(row) + 0.5) / CGFloat(rows) * usableHeight
        let y = yAxis == .downward ? max(size.height, 1) - yFromBottom : yFromBottom
        return CGPoint(x: x, y: y)
    }

    private func clamp(_ value: Int, _ low: Int, _ high: Int) -> Int {
        min(max(value, low), high)
    }
}
