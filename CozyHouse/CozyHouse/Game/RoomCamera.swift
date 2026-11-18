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
///
/// Rooms with several floors (the big deck's split-level terraces, Shannon 16 Nov): every floor is a block of the room's
/// grid with its own camera (`TreeCatalog.View.Floor`). Room metres stay what they are everywhere else (floorX/floorZ
/// of a square), and `point` finds the floor whose block holds the spot, turns the spot into that floor's own metres
/// and draws it with that floor's camera. So furniture, characters and outlines just follow the terrace they're on.
struct RoomCamera {
    let view: TreeCatalog.View
    private let grid = Treehouse.grid
    private let floors: [TreeCatalog.View.Floor]
    private let blocked: Set<GridPoint>

    init(view: TreeCatalog.View) {
        self.view = view
        floors = view.floors ?? []
        blocked = Set(view.blocked.compactMap { key in
            let parts = key.split(separator: ",").compactMap { Int($0) }
            return parts.count == 2 ? GridPoint(col: parts[0], row: parts[1]) : nil
        })
    }

    /// Several floors (terraces), each with its own camera?
    var isMultiFloor: Bool { !floors.isEmpty }

    var sceneSize: CGSize { CGSize(width: grid.sceneW, height: grid.sceneH) }

    func k(_ z: Double) -> Double { view.cam / (view.cam + z) }

    /// Design space (y down) -> SpriteKit (y up, centred).
    func toScene(_ sx: Double, _ sy: Double) -> CGPoint {
        CGPoint(x: sx - grid.sceneW / 2, y: grid.sceneH / 2 - sy)
    }

    func fromScene(_ p: CGPoint) -> (sx: Double, sy: Double) {
        (Double(p.x) + grid.sceneW / 2, grid.sceneH / 2 - Double(p.y))
    }

    // MARK: Floors

    /// Which floor a square belongs to (multi-floor rooms; nil if none, or a one-floor room).
    func floorIndex(col: Int, row: Int) -> Int? {
        floors.firstIndex { $0.contains(col: col, row: row) }
    }

    /// Are two squares on the same floor? (Always, in a one-floor room.)
    func sameFloor(_ a: GridPoint, _ b: GridPoint) -> Bool {
        guard isMultiFloor else { return true }
        guard let i = floorIndex(col: a.col, row: a.row) else { return false }
        return i == floorIndex(col: b.col, row: b.row)
    }

    /// The floor holding a spot given in room metres, and the spot in that floor's own metres. A spot on the edge of a
    /// block (an outline's far corner) belongs to the floor of `square` if given, else to the nearest block.
    private func locate(x: Double, z: Double, square: GridPoint? = nil) -> (floor: TreeCatalog.View.Floor, x: Double, z: Double) {
        let vc = (x - grid.x0) / grid.g, vr = (z - grid.z0) / grid.g
        let f: TreeCatalog.View.Floor
        if let square, let i = floorIndex(col: square.col, row: square.row) {
            f = floors[i]
        } else if let i = floorIndex(col: Int(vc.rounded(.down)), row: Int(vr.rounded(.down))) {
            f = floors[i]
        } else {
            f = floors.min { distance(vc, vr, $0) < distance(vc, vr, $1) }!
        }
        return (f, f.x0 + (vc - Double(f.c0)) * grid.g, f.z0 + (vr - Double(f.r0)) * grid.g)
    }

    private func distance(_ c: Double, _ r: Double, _ f: TreeCatalog.View.Floor) -> Double {
        let dc = max(Double(f.c0) - c, 0, c - Double(f.c0 + f.cols))
        let dr = max(Double(f.r0) - r, 0, r - Double(f.r0 + f.rows))
        return dc * dc + dr * dr
    }

    private func project(_ f: TreeCatalog.View.Floor, x: Double, y: Double, z: Double) -> CGPoint {
        let kk = f.cam / (f.cam + z)
        return toScene(f.cx + f.u * kk * x, f.cy + f.u * kk * (f.camY - y))
    }

    // MARK: Points and sizes

    /// A point in the room (x across, y up, z away from you; metres) on screen.
    func point(x: Double, y: Double = 0, z: Double) -> CGPoint {
        if isMultiFloor {
            let l = locate(x: x, z: z)
            return project(l.floor, x: l.x, y: y, z: l.z)
        }
        let kk = k(z)
        return toScene(view.cx + view.u * kk * x, view.cy + view.u * kk * (view.camY - y))
    }

    /// How many scene units one metre is at depth z (one-floor rooms; see `unitsPerMetre(atX:z:)`).
    func unitsPerMetre(atZ z: Double) -> CGFloat { CGFloat(view.u * k(z)) }

    /// How many scene units one metre is at a spot in the room (on whichever terrace it is).
    func unitsPerMetre(atX x: Double, z: Double) -> CGFloat {
        guard isMultiFloor else { return unitsPerMetre(atZ: z) }
        let l = locate(x: x, z: z)
        return CGFloat(l.floor.u * l.floor.cam / (l.floor.cam + l.z))
    }

    /// The size characters are drawn at before the scene scales them for where they stand: the front of the room
    /// (of the first floor, in a multi-floor room).
    var referenceUnitsPerMetre: CGFloat {
        isMultiFloor ? CGFloat(floors[0].u) : unitsPerMetre(atZ: 0)
    }

    /// Draw order of something standing at a spot: further away first, then left to right. One-floor rooms sort by
    /// depth (as always); terraces by how far down the screen the spot is, which also puts a lower terrace in front.
    func depth(x: Double, z: Double) -> CGFloat {
        guard isMultiFloor else { return CGFloat(-z * 100 + x * 0.1) }
        return -point(x: x, z: z).y + CGFloat(x * 0.001)
    }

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
        if isMultiFloor {
            // All four corners on the floor of the block's first square, even where they touch the next block.
            let square = GridPoint(col: col, row: row)
            let corner = { (x: Double, z: Double) -> CGPoint in
                let l = self.locate(x: x, z: z, square: square)
                return self.project(l.floor, x: l.x, y: 0, z: l.z)
            }
            return [corner(x0, z0), corner(x1, z0), corner(x1, z1), corner(x0, z1)]
        }
        return [point(x: x0, z: z0), point(x: x1, z: z0), point(x: x1, z: z1), point(x: x0, z: z1)]
    }

    /// Where a scene point lands on the floor, in squares (fractional). nil above the horizon.
    /// Terraces: the floor whose real (not blocked) square is under the point; nil if there's none.
    func floorPosition(at p: CGPoint) -> (col: Double, row: Double)? {
        let (sx, sy) = fromScene(p)
        if isMultiFloor {
            for f in floors {
                guard let l = local(f, sx: sx, sy: sy) else { continue }
                let lc = (l.x - f.x0) / grid.g, lr = (l.z - f.z0) / grid.g
                guard lc >= 0, lr >= 0, lc < Double(f.cols), lr < Double(f.rows) else { continue }
                let square = GridPoint(col: f.c0 + Int(lc), row: f.r0 + Int(lr))
                if !blocked.contains(square) { return (Double(f.c0) + lc, Double(f.r0) + lr) }
            }
            return nil
        }
        let kk = (sy - view.cy) / (view.u * view.camY)
        guard kk > 0 else { return nil }
        let x = (sx - view.cx) / (view.u * kk)
        let z = view.cam / kk - view.cam
        return ((x - grid.x0) / grid.g, (z - grid.z0) / grid.g)
    }

    /// A design-space point on one floor's plane, in that floor's metres. nil above its horizon.
    private func local(_ f: TreeCatalog.View.Floor, sx: Double, sy: Double) -> (x: Double, z: Double)? {
        let kk = (sy - f.cy) / (f.u * f.camY)
        guard kk > 0 else { return nil }
        return ((sx - f.cx) / (f.u * kk), f.cam / kk - f.cam)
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
            if let spot = spot(holding: item) {
                // In a spot (the terraces): exactly in its middle, even when whole squares can't quite be.
                return (floorX(col: Double(spot.c) + Double(spot.cols) / 2), 0,
                        floorZ(row: Double(spot.r) + Double(spot.rows - def.footprint.rows) / 2) + grid.inset)
            }
            return (floorX(col: Double(item.col) + Double(def.footprint.cols) / 2), 0,
                    floorZ(row: Double(item.row)) + grid.inset)
        }
    }

    // MARK: Spots (the terraces)

    var spots: [TreeCatalog.View.Spot] { view.spots ?? [] }

    /// The spot a floor piece stands in, if it's placed the way spots place it.
    func spot(holding item: PlacedItem) -> TreeCatalog.View.Spot? {
        guard item.surface == .floor, GridLogic.usesSpots(item.definition) else { return nil }
        let origin = GridPoint(col: item.col, row: item.row)
        return spots.first { $0.contains(origin) && $0.fits(item.footprint) && $0.origin(for: item.footprint) == origin }
    }

    /// A spot's outline on screen (on its own terrace).
    func quad(of spot: TreeCatalog.View.Spot) -> [CGPoint] {
        floorQuad(col: spot.c, row: spot.r, cols: spot.cols, rows: spot.rows)
    }

    /// The middle of a spot's floor on screen.
    func middle(of spot: TreeCatalog.View.Spot) -> CGPoint {
        point(x: floorX(col: Double(spot.c) + Double(spot.cols) / 2), z: floorZ(row: Double(spot.r) + Double(spot.rows) / 2))
    }
}
