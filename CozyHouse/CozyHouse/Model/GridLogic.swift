import Foundation

/// Grid rules. A treehouse room has two grids: the floor (7 x 8 squares of 0.5 m, row 0 at the
/// front) and the back wall (where pictures, shelves and lights hang).
/// A floor piece must be fully on the floor and may not overlap another floor piece or a blocked
/// square (the café counter). Rugs never block anything. Wall pieces only need a free spot on the wall.
/// Pure functions, used by the UI and the store.
enum GridLogic {

    static func grid(of surface: Surface, in room: Room) -> GridSize {
        switch surface {
        case .back: return GridSize(cols: room.grid.cols, rows: room.wallRows)
        default: return Treehouse.floorGrid(for: room)          // a bare deck is shallower
        }
    }

    static func surface(for def: ItemDefinition) -> Surface {
        def.layer == .wall ? .back : .floor
    }

    static func cells(at origin: GridPoint, size: GridSize) -> [GridPoint] {
        var result: [GridPoint] = []
        for r in origin.row..<(origin.row + size.rows) {
            for c in origin.col..<(origin.col + size.cols) {
                result.append(GridPoint(col: c, row: r))
            }
        }
        return result
    }

    static func fits(_ size: GridSize, at origin: GridPoint, in grid: GridSize) -> Bool {
        origin.col >= 0 && origin.row >= 0
            && origin.col + size.cols <= grid.cols
            && origin.row + size.rows <= grid.rows
    }

    /// Squares already used by pieces of one layer on one surface, optionally ignoring one item (the one being moved).
    static func occupied(by items: [PlacedItem], surface: Surface, layer: ItemLayer,
                         ignoring ignoredID: String? = nil) -> Set<GridPoint> {
        var set = Set<GridPoint>()
        for item in items where item.id != ignoredID && item.surface == surface && item.definition.layer == layer {
            set.formUnion(cells(at: GridPoint(col: item.col, row: item.row), size: item.footprint))
        }
        return set
    }

    // A room picture fills the phone's height, so its sides are cropped: on today's iPhones (19.5:9) about 412 of the
    // drawing space's 1024 units either side of the middle are visible (iPhone 17 Pro Max: 220 pt / 0.534). Furniture
    // must stay fully on screen (Shannon, 15 Nov: plants were cut off at the edges).
    static let visibleHalfWidth: Double = 405

    /// Is the whole piece on screen, standing at `origin`? (Its picture's full width at its depth.)
    static func onScreen(_ def: ItemDefinition, at origin: GridPoint, on surface: Surface, room: Room) -> Bool {
        onScreen(def, at: origin, on: surface, camera: RoomCamera(view: Treehouse.view(for: room)))
    }

    static func onScreen(_ def: ItemDefinition, at origin: GridPoint, on surface: Surface, camera: RoomCamera) -> Bool {
        let probe = PlacedItem(id: "", roomID: "", type: def.id, surface: surface, col: origin.col, row: origin.row,
                               rotation: 0, placedBy: "", lastEditor: "")
        let a = camera.anchor(of: probe)
        let perMetre = Double(camera.unitsPerMetre(atX: a.x, z: a.z))
        let middle = Double(camera.point(x: a.x, y: 0, z: a.z).x)       // scene x, 0 = the screen's middle
        // Terraces that slide sideways (off for now) only need a piece inside the picture (1194 wide, a little margin).
        let limit = camera.isMultiFloor && Treehouse.terracesSlide
            ? Double(camera.backgroundFrame.width) / 2 - 20 : visibleHalfWidth
        return abs(middle) + Double(def.width) / 2 * perMetre <= limit
    }

    static func canPlace(_ def: ItemDefinition, at origin: GridPoint, on surface: Surface,
                         room: Room, items: [PlacedItem], ignoring ignoredID: String? = nil) -> Bool {
        guard surface == self.surface(for: def) else { return false }
        guard fits(def.footprint, at: origin, in: grid(of: surface, in: room)) else { return false }
        let spots = self.spots(in: room)
        if surface == .floor, !spots.isEmpty {
            if usesSpots(def) {
                // A group set (the terraces): in the middle of a spot it fits, and nothing else in that spot.
                guard let spot = spots.first(where: { $0.fits(def.footprint) && $0.origin(for: def.footprint) == origin }),
                      !isTaken(spot, items: items, ignoring: ignoredID) else { return false }
            } else {
                // A little thing: anywhere free, but never in a spot (they're kept for the sets).
                let squares = cells(at: origin, size: def.footprint)
                guard !spots.contains(where: { s in squares.contains { s.contains($0) } }) else { return false }
            }
        }
        guard onScreen(def, at: origin, on: surface, room: room) else { return false }
        if surface == .floor, let floors = Treehouse.view(for: room).floors {
            // Terraces: all of it on one terrace, and only on real floor (rugs too: no rugs over the steps).
            let squares = cells(at: origin, size: def.footprint)
            guard let f = floors.first(where: { $0.contains(col: origin.col, row: origin.row) }),
                  squares.allSatisfy({ f.contains(col: $0.col, row: $0.row) }) else { return false }
            let blocked = Treehouse.blockedCells(for: room)
            guard squares.allSatisfy({ !blocked.contains($0) }) else { return false }
        }
        if def.layer == .rug { return true }
        var taken = occupied(by: items, surface: surface, layer: def.layer, ignoring: ignoredID)
        if surface == .floor { taken.formUnion(Treehouse.blockedCells(for: room)) }
        return cells(at: origin, size: def.footprint).allSatisfy { !taken.contains($0) }
    }

    /// Free spot for a new piece: its preferred spot if the catalog gives one (railing pieces on the railing), else the
    /// middle of the floor or the upper middle of the wall; failing that, the nearest free square to it.
    /// Rooms with spots (the terraces): the spot you tapped if given and the piece fits there, else the first free spot
    /// it fits, in the catalog's order (the front terrace first).
    static func freeSpot(for def: ItemDefinition, room: Room, items: [PlacedItem],
                         preferring spot: Int? = nil) -> (GridPoint, Surface)? {
        let surface = surface(for: def)
        let spots = self.spots(in: room)
        if surface == .floor, !spots.isEmpty, usesSpots(def) {
            var order = Array(spots.indices)
            if let spot, let i = order.firstIndex(of: spot) { order.insert(order.remove(at: i), at: 0) }
            return order.lazy.map { spots[$0].origin(for: def.footprint) }
                .first { canPlace(def, at: $0, on: surface, room: room, items: items) }
                .map { ($0, surface) }
        }
        let grid = grid(of: surface, in: room)
        let size = def.footprint
        guard grid.rows - size.rows >= 0 && grid.cols - size.cols >= 0 else { return nil }
        var centerC = Double(grid.cols - size.cols) / 2
        var centerR = Double(grid.rows - size.rows) * (surface == .back ? 0.45 : 0.5)
        if surface == .floor, let front = Treehouse.view(for: room).floors?.first {
            // Terraces: start in the middle of the first (biggest, front) terrace.
            centerC = Double(front.c0) + Double(front.cols - size.cols) / 2
            centerR = Double(front.r0) + Double(front.rows - size.rows) * 0.45
        }
        var colWeight = 1.0
        if let spot = def.preferredSpot {
            centerC = Double(min(max(spot.col, 0), grid.cols - size.cols))
            centerR = Double(min(max(spot.row, 0), grid.rows - size.rows))
            colWeight = 4         // if taken, move up or down a row (still on the rail) before sliding onto the trunk
        }
        var candidates: [GridPoint] = []
        for r in 0...(grid.rows - size.rows) {
            for c in 0...(grid.cols - size.cols) {
                candidates.append(GridPoint(col: c, row: r))
            }
        }
        candidates.sort {
            let a = colWeight * pow(Double($0.col) - centerC, 2) + pow(Double($0.row) - centerR, 2)
            let b = colWeight * pow(Double($1.col) - centerC, 2) + pow(Double($1.row) - centerR, 2)
            return a < b
        }
        return candidates.first { canPlace(def, at: $0, on: surface, room: room, items: items) }.map { ($0, surface) }
    }

    /// The free spot closest to where a piece is now (for pieces that have to move: off screen, or behind a railing).
    static func nearestSpot(for item: PlacedItem, room: Room, items: [PlacedItem]) -> GridPoint? {
        let def = item.definition
        let spots = self.spots(in: room)
        if item.surface == .floor, !spots.isEmpty, usesSpots(def) {
            func distance(_ s: TreeCatalog.View.Spot) -> Int {
                abs(s.c + s.cols / 2 - item.col) * 2 + abs(s.r + s.rows / 2 - item.row)
            }
            return spots.sorted { distance($0) < distance($1) }
                .map { $0.origin(for: def.footprint) }
                .first { canPlace(def, at: $0, on: item.surface, room: room, items: items, ignoring: item.id) }
        }
        let grid = grid(of: item.surface, in: room)
        guard grid.rows >= def.footprint.rows, grid.cols >= def.footprint.cols else { return nil }
        var candidates: [GridPoint] = []
        for r in 0...(grid.rows - def.footprint.rows) {
            for c in 0...(grid.cols - def.footprint.cols) { candidates.append(GridPoint(col: c, row: r)) }
        }
        candidates.sort {
            let a = abs($0.col - item.col) * 2 + abs($0.row - item.row)
            let b = abs($1.col - item.col) * 2 + abs($1.row - item.row)
            return a < b
        }
        return candidates.first { canPlace(def, at: $0, on: item.surface, room: room, items: items, ignoring: item.id) }
    }

    // MARK: Spots (the terraces)

    /// Does this piece stand only in spots (where the room has them)? The group sets do; little things don't.
    static func usesSpots(_ def: ItemDefinition) -> Bool { Treehouse.groupSetIDs.contains(def.id) }

    /// The room's spots for group sets (none: anywhere on the floor, as in every other room).
    static func spots(in room: Room) -> [TreeCatalog.View.Spot] { Treehouse.view(for: room).spots ?? [] }

    /// Could this piece stand in this spot if it were free? (Its size, real floor, inside the picture.)
    static func spotTakes(_ def: ItemDefinition, _ spot: TreeCatalog.View.Spot, room: Room) -> Bool {
        spot.fits(def.footprint) && canPlace(def, at: spot.origin(for: def.footprint), on: .floor, room: room, items: [])
    }

    /// Is a floor piece standing in this spot (other than `ignoredID`)?
    static func isTaken(_ spot: TreeCatalog.View.Spot, items: [PlacedItem], ignoring ignoredID: String? = nil) -> Bool {
        items.contains { $0.id != ignoredID && $0.surface == .floor && spot.contains(GridPoint(col: $0.col, row: $0.row)) }
    }

    /// Clamp an origin so an item of `size` stays inside the grid (used while dragging).
    static func clamp(_ origin: GridPoint, size: GridSize, grid: GridSize) -> GridPoint {
        GridPoint(col: min(max(origin.col, 0), max(grid.cols - size.cols, 0)),
                  row: min(max(origin.row, 0), max(grid.rows - size.rows, 0)))
    }
}
