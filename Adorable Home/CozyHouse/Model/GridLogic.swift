import Foundation

/// Grid rules. A room has 5 grids: the floor, the loft and 3 walls (see `Surface`).
/// An item must be fully inside its surface's grid and may not overlap another item
/// on the same surface and layer (so furniture can stand on a rug), nor the stairs.
/// Furniture goes on the floor or the loft, wall items on walls. Pure functions, used by the UI and the store.
enum GridLogic {

    static func grid(of surface: Surface, in room: Room) -> GridSize {
        switch surface {
        case .floor: return room.grid
        case .loft: return GridSize(cols: room.grid.cols, rows: room.loftRows)
        case .back: return GridSize(cols: room.grid.cols, rows: room.wallRows)
        case .left, .right: return GridSize(cols: room.grid.rows, rows: room.wallRows)
        }
    }

    /// Surfaces an item of this kind may go on, in the order new items try them.
    static func surfaces(for def: ItemDefinition) -> [Surface] {
        def.layer == .wall ? [.back, .left, .right] : [.floor, .loft]
    }

    /// Floor cells taken by the stairs (left wall, from the front of the room back to the loft).
    static func stairsCells(in room: Room) -> Set<GridPoint> {
        guard room.loftRows > 0 else { return [] }
        var set = Set<GridPoint>()
        for r in room.loftRows..<max(room.grid.rows, room.loftRows) {
            for c in 0..<min(GameConfig.stairsWidth, room.grid.cols) { set.insert(GridPoint(col: c, row: r)) }
        }
        return set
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

    /// Cells already used on one surface + layer, optionally ignoring one item (the one being moved).
    static func occupied(by items: [PlacedItem], surface: Surface, layer: ItemLayer,
                         ignoring ignoredID: String? = nil) -> Set<GridPoint> {
        var set = Set<GridPoint>()
        for item in items where item.id != ignoredID && item.surface == surface && item.definition.layer == layer {
            set.formUnion(cells(at: GridPoint(col: item.col, row: item.row), size: item.footprint))
        }
        return set
    }

    static func canPlace(_ def: ItemDefinition, rotation: Int, at origin: GridPoint, on surface: Surface,
                         room: Room, items: [PlacedItem], ignoring ignoredID: String? = nil) -> Bool {
        guard surfaces(for: def).contains(surface) else { return false }
        let size = PlacedItem.footprint(of: def, rotation: rotation)
        guard fits(size, at: origin, in: grid(of: surface, in: room)) else { return false }
        var taken = occupied(by: items, surface: surface, layer: def.layer, ignoring: ignoredID)
        if surface == .floor { taken.formUnion(stairsCells(in: room)) }
        return cells(at: origin, size: size).allSatisfy { !taken.contains($0) }
    }

    /// Free spot for a new item: middle of the floor, or middle of the first wall with room.
    static func freeSpot(for def: ItemDefinition, room: Room, items: [PlacedItem]) -> (GridPoint, Surface)? {
        for surface in surfaces(for: def) {
            if let p = freeSpot(for: def, on: surface, room: room, items: items) { return (p, surface) }
        }
        return nil
    }

    private static func freeSpot(for def: ItemDefinition, on surface: Surface, room: Room, items: [PlacedItem]) -> GridPoint? {
        let grid = grid(of: surface, in: room)
        let size = def.footprint
        guard grid.rows - size.rows >= 0 && grid.cols - size.cols >= 0 else { return nil }
        let centerC = Double(grid.cols - size.cols) / 2
        // Walls: prefer the upper part (above the loft); decks: the middle.
        let centerR = Double(grid.rows - size.rows) * (surface.isWall ? 0.25 : 0.5)
        var candidates: [GridPoint] = []
        for r in 0...(grid.rows - size.rows) {
            for c in 0...(grid.cols - size.cols) {
                candidates.append(GridPoint(col: c, row: r))
            }
        }
        candidates.sort {
            let a = pow(Double($0.col) - centerC, 2) + pow(Double($0.row) - centerR, 2)
            let b = pow(Double($1.col) - centerC, 2) + pow(Double($1.row) - centerR, 2)
            return a < b
        }
        return candidates.first { canPlace(def, rotation: 0, at: $0, on: surface, room: room, items: items) }
    }

    /// Clamp an origin so an item of `size` stays inside the grid (used while dragging).
    static func clamp(_ origin: GridPoint, size: GridSize, grid: GridSize) -> GridPoint {
        GridPoint(col: min(max(origin.col, 0), max(grid.cols - size.cols, 0)),
                  row: min(max(origin.row, 0), max(grid.rows - size.rows, 0)))
    }
}
