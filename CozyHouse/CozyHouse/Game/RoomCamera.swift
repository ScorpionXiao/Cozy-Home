import CoreGraphics

/// The camera of one treehouse room picture (one-point perspective, metres), exactly as in
/// TreehouseV3/README.md:
///
///     k  = cam / (cam + z)
///     sx = cx + u · k · x
///     sy = cy + u · k · (camY − y)
///
/// (sx, sy) is in the design's 1024 x 1790 drawing space with y pointing DOWN. SpriteKit's y points
/// up, so `point(...)` returns scene coordinates with the origin at the middle of that space.
struct RoomCamera {
    let view: TreeCatalog.View
    private let grid = Treehouse.grid

    init(view: TreeCatalog.View) { self.view = view }

    var sceneSize: CGSize { CGSize(width: grid.sceneW, height: grid.sceneH) }

    func k(_ z: Double) -> Double { view.cam / (view.cam + z) }

    /// Design space (y down) -> SpriteKit (y up, centred).
    func toScene(_ sx: Double, _ sy: Double) -> CGPoint {
        CGPoint(x: sx - grid.sceneW / 2, y: grid.sceneH / 2 - sy)
    }

    func fromScene(_ p: CGPoint) -> (sx: Double, sy: Double) {
        (Double(p.x) + grid.sceneW / 2, grid.sceneH / 2 - Double(p.y))
    }

    /// A point in the room (x across, y up, z away from you; metres) on screen.
    func point(x: Double, y: Double = 0, z: Double) -> CGPoint {
        let kk = k(z)
        return toScene(view.cx + view.u * kk * x, view.cy + view.u * kk * (view.camY - y))
    }

    /// How many scene units one metre is at depth z.
    func unitsPerMetre(atZ z: Double) -> CGFloat { CGFloat(view.u * k(z)) }

    /// The room picture's frame: x = 512·(1 − zoom) − 85·zoom, y = 0, 1194·zoom x 1790·zoom.
    var backgroundFrame: CGRect {
        let zoom = view.zoom
        let x = 512 * (1 - zoom) - 85 * zoom, w = 1194 * zoom, h = grid.sceneH * zoom
        let topLeft = toScene(x, 0)
        return CGRect(x: topLeft.x, y: topLeft.y - h, width: w, height: h)
    }

    // MARK: Floor squares

    func floorX(col: Double) -> Double { grid.x0 + col * grid.g }
    func floorZ(row: Double) -> Double { grid.z0 + row * grid.g }

    /// Corners of a block of floor squares (front-left square col,row; n across, m deep).
    func floorQuad(col: Int, row: Int, cols n: Int, rows m: Int) -> [CGPoint] {
        let x0 = floorX(col: Double(col)), x1 = floorX(col: Double(col + n))
        let z0 = floorZ(row: Double(row)), z1 = floorZ(row: Double(row + m))
        return [point(x: x0, z: z0), point(x: x1, z: z0), point(x: x1, z: z1), point(x: x0, z: z1)]
    }

    /// Where a scene point lands on the floor, in squares (fractional). nil above the horizon.
    func floorPosition(at p: CGPoint) -> (col: Double, row: Double)? {
        let (sx, sy) = fromScene(p)
        let kk = (sy - view.cy) / (view.u * view.camY)
        guard kk > 0 else { return nil }
        let x = (sx - view.cx) / (view.u * kk)
        let z = view.cam / kk - view.cam
        return ((x - grid.x0) / grid.g, (z - grid.z0) / grid.g)
    }

    /// Where a scene point lands on the back wall, in metres.
    func wallPosition(at p: CGPoint) -> (x: Double, y: Double) {
        let (sx, sy) = fromScene(p)
        let kd = k(grid.wallZ)
        return ((sx - view.cx) / (view.u * kd), view.camY - (sy - view.cy) / (view.u * kd))
    }

    // MARK: Pieces

    /// Where a piece stands, in metres. Floor pieces: bottom centre at (x, 0, z), z a little behind the
    /// front edge of their squares. Rugs: centred on their squares. Wall pieces: centred at (x, y) on the back wall.
    func anchor(of item: PlacedItem) -> (x: Double, y: Double, z: Double) {
        let def = item.definition
        switch def.layer {
        case .wall:
            let half = Double(def.width) / 2
            let x = min(max(Treehouse.wallX(col: item.col), -grid.wallX + half), grid.wallX - half)
            return (x, Treehouse.wallY(row: item.row), grid.wallZ)
        case .rug:
            return (floorX(col: Double(item.col) + Double(def.footprint.cols) / 2), 0,
                    floorZ(row: Double(item.row) + Double(def.footprint.rows) / 2))
        case .floor:
            return (floorX(col: Double(item.col) + Double(def.footprint.cols) / 2), 0,
                    floorZ(row: Double(item.row)) + grid.inset)
        }
    }
}
