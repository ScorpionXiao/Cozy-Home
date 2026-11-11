import CoreGraphics

/// The "stage" camera: each room is a tall box seen from the front, like a shoebox
/// or a dollhouse with the front wall removed. You see the ceiling, the back wall,
/// both side walls and the floor, all meeting at one vanishing point. Rooms are
/// double-decked: a loft platform runs along the back wall, reached by stairs.
///
///   ┌─────────────────────────┐  front edge of the ceiling = top of the screen
///   │ ╲      ceiling        ╱ │
///   │   ┌───────────────┐     │
///   │   │   back wall    │    │  side walls
///   │  ═╪═══ loft ═══════╪═   │  loft (upper deck) at loftHeight, loftRows deep
///   │   │               │     │
///   │   └───────────────┘     │
///   │ ╱    floor grid      ╲  │  floor (lower deck), row 0 = back
///   └─────────────────────────┘  front edge of the floor = bottom of the screen
///
/// The grids saved in Firestore don't change with the camera; only the drawing does.
/// Units: one cell at the FRONT of the stage is `cell` wide. Heights are in cells.
/// Tweak the look with the stage* values in GameConfig.
struct StageProjection {
    let grid: GridSize                  // floor (lower deck): cols x rows deep
    let cell: CGFloat
    var loftRows: Int = 0               // depth of the loft from the back wall (0 = no loft)
    var wallRows: Int = GameConfig.wallGridRows
    var backScale: CGFloat = GameConfig.stageBackScale
    var cameraHeight: CGFloat = GameConfig.stageCameraHeight
    var roomHeight: CGFloat = GameConfig.stageRoomHeight
    var loftHeight: CGFloat = GameConfig.stageLoftHeight

    private var camY: CGFloat { cameraHeight * cell }

    /// Perspective scale at depth `row` (0 = back wall ... grid.rows = front edge).
    func scale(atRow row: CGFloat) -> CGFloat {
        let zFar = 1 / backScale
        let t = row / CGFloat(max(grid.rows, 1))
        return 1 / (zFar + (1 - zFar) * t)
    }

    private func row(forScale s: CGFloat) -> CGFloat {
        let zFar = 1 / backScale
        return (1 / s - zFar) / (1 - zFar) * CGFloat(grid.rows)
    }

    /// Where a 3D point appears. col: 0...cols (left to right), row: 0...rows (back to front),
    /// height: cells above the floor. (0, 0) is the middle of the floor's front edge.
    func point(col: CGFloat, row: CGFloat, height: CGFloat = 0) -> CGPoint {
        let s = scale(atRow: row)
        return CGPoint(x: (col - CGFloat(grid.cols) / 2) * cell * s,
                       y: camY * (1 - s) + height * cell * s)
    }

    /// The (fractional col, row) on the horizontal plane at `height` under a screen point,
    /// clamped between the back wall and the front edge.
    func planePosition(at p: CGPoint, height: CGFloat) -> (col: CGFloat, row: CGFloat) {
        let denom = camY - height * cell
        guard abs(denom) > 0.001 else { return (0, 0) }
        let s = min(max((camY - p.y) / denom, backScale), 1)
        return (p.x / (cell * s) + CGFloat(grid.cols) / 2, row(forScale: s))
    }

    /// Base height of a surface's plane (floor 0, loft = loftHeight).
    func baseHeight(of surface: Surface) -> CGFloat {
        surface == .loft ? loftHeight : 0
    }

    /// Which deck the point is on: the loft if it's over the loft's top, otherwise the floor.
    func deckPosition(at p: CGPoint) -> (deck: Surface, col: CGFloat, row: CGFloat) {
        if loftRows > 0, Self.path(loftTop).contains(p) {
            let f = planePosition(at: p, height: loftHeight)
            return (.loft, f.col, f.row)
        }
        let f = planePosition(at: p, height: 0)
        return (.floor, f.col, f.row)
    }

    // MARK: Shapes

    /// A rectangle of cells on a horizontal plane (floor, loft or the top of a box).
    func quad(col: CGFloat, row: CGFloat, cols: CGFloat, rows: CGFloat, height: CGFloat = 0) -> [CGPoint] {
        [point(col: col, row: row + rows, height: height),          // front left
         point(col: col + cols, row: row + rows, height: height),   // front right
         point(col: col + cols, row: row, height: height),          // back right
         point(col: col, row: row, height: height)]                 // back left
    }

    private var c: CGFloat { CGFloat(grid.cols) }
    private var r: CGFloat { CGFloat(grid.rows) }

    var floorQuad: [CGPoint] { quad(col: 0, row: 0, cols: c, rows: r) }
    var ceilingQuad: [CGPoint] { quad(col: 0, row: 0, cols: c, rows: r, height: roomHeight) }
    var backWall: [CGPoint] {
        [point(col: 0, row: 0), point(col: c, row: 0), point(col: c, row: 0, height: roomHeight), point(col: 0, row: 0, height: roomHeight)]
    }
    var leftWall: [CGPoint] {
        [point(col: 0, row: r), point(col: 0, row: 0), point(col: 0, row: 0, height: roomHeight), point(col: 0, row: r, height: roomHeight)]
    }
    var rightWall: [CGPoint] {
        [point(col: c, row: r), point(col: c, row: 0), point(col: c, row: 0, height: roomHeight), point(col: c, row: r, height: roomHeight)]
    }
    var loftTop: [CGPoint] { quad(col: 0, row: 0, cols: c, rows: CGFloat(loftRows), height: loftHeight) }
    /// The loft's front edge, seen as a thick board.
    var loftFront: [CGPoint] {
        let lr = CGFloat(loftRows), t = GameConfig.stageLoftThickness
        return [point(col: 0, row: lr, height: loftHeight - t), point(col: c, row: lr, height: loftHeight - t),
                point(col: c, row: lr, height: loftHeight), point(col: 0, row: lr, height: loftHeight)]
    }

    /// The whole stage is exactly the front opening: cols wide, roomHeight tall.
    var bounds: CGRect {
        CGRect(x: -c / 2 * cell, y: 0, width: c * cell, height: roomHeight * cell)
    }

    // MARK: Wall grids

    /// A point on a wall. `along` = wall column coordinate (back wall: from the left;
    /// side walls: from the back corner toward you), `up` = height above the floor in cells.
    func wallPoint(_ wall: Surface, along: CGFloat, up: CGFloat) -> CGPoint {
        switch wall {
        case .left: return point(col: 0, row: along, height: up)
        case .right: return point(col: c, row: along, height: up)
        default: return point(col: along, row: 0, height: up)
        }
    }

    /// Outline of a block of wall cells. Wall row 0 is the TOP row of the wall grid.
    func wallQuad(_ wall: Surface, col: CGFloat, row: CGFloat, cols: CGFloat, rows: CGFloat) -> [CGPoint] {
        let top = CGFloat(wallRows) - row, bottom = top - rows
        return [wallPoint(wall, along: col, up: bottom), wallPoint(wall, along: col + cols, up: bottom),
                wallPoint(wall, along: col + cols, up: top), wallPoint(wall, along: col, up: top)]
    }

    /// Which wall is under a screen point, and where on its grid (fractional col, row; row 0 = top).
    func wallPosition(at p: CGPoint) -> (wall: Surface, col: CGFloat, row: CGFloat)? {
        let half = c / 2 * cell
        // The loft is in front of the walls.
        if loftRows > 0, Self.path(loftTop).contains(p) || Self.path(loftFront).contains(p) { return nil }
        if Self.path(backWall).contains(p) {
            let s = backScale
            return (.back, p.x / (cell * s) + c / 2, CGFloat(wallRows) - (p.y - camY * (1 - s)) / (cell * s))
        }
        for wall in [Surface.left, .right] where Self.path(wall == .left ? leftWall : rightWall).contains(p) {
            let s = min(max(abs(p.x) / half, backScale), 1)
            return (wall, row(forScale: s), CGFloat(wallRows) - (p.y - camY * (1 - s)) / (cell * s))
        }
        return nil
    }

    func floorQuadContains(_ p: CGPoint) -> Bool {
        Self.path(floorQuad).contains(p)
    }

    static func path(_ pts: [CGPoint]) -> CGPath {
        let p = CGMutablePath()
        p.addLines(between: pts)
        p.closeSubpath()
        return p
    }
}
