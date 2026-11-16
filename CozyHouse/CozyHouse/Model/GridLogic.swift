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
        let perMetre = Double(camera.unitsPerMetre(atZ: a.z))
        let middle = Double(camera.point(x: a.x, y: 0, z: a.z).x)       // scene x, 0 = the screen's middle
        return abs(middle) + Double(def.width) / 2 * perMetre <= visibleHalfWidth
    }

    static func canPlace(_ def: ItemDefinition, at origin: GridPoint, on surface: Surface,
                         room: Room, items: [PlacedItem], ignoring ignoredID: String? = nil) -> Bool {
        guard surface == self.surface(for: def) else { return false }
        guard fits(def.footprint, at: origin, in: grid(of: surface, in: room)) else { return false }
        guard onScreen(def, at: origin, on: surface, room: room) else { return false }
        if def.layer == .rug { return true }
        var taken = occupied(by: items, surface: surface, layer: def.layer, ignoring: ignoredID)
        if surface == .floor { taken.formUnion(Treehouse.blockedCells(for: room)) }
        return cells(at: origin, size: def.footprint).allSatisfy { !taken.contains($0) }
    }

    /// Free spot for a new piece: its preferred spot if the catalog gives one (railing pieces on the railing), else the
    /// middle of the floor or the upper middle of the wall; failing that, the nearest free square to it.
    static func freeSpot(for def: ItemDefinition, room: Room, items: [PlacedItem]) -> (GridPoint, Surface)? {
        let surface = surface(for: def)
        let grid = grid(of: surface, in: room)
        let size = def.footprint
        guard grid.rows - size.rows >= 0 && grid.cols - size.cols >= 0 else { return nil }
        var centerC = Double(grid.cols - size.cols) / 2
        var centerR = Double(grid.rows - size.rows) * (surface == .back ? 0.45 : 0.5)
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

    /// Clamp an origin so an item of `size` stays inside the grid (used while dragging).
    static func clamp(_ origin: GridPoint, size: GridSize, grid: GridSize) -> GridPoint {
        GridPoint(col: min(max(origin.col, 0), max(grid.cols - size.cols, 0)),
                  row: min(max(origin.row, 0), max(grid.rows - size.rows, 0)))
    }
}
