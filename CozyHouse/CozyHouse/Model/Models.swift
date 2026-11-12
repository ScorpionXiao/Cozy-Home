import Foundation

// Plain game data. No Firebase or SpriteKit in this file, so it's easy to read and test.
//
// Firestore layout (see HouseStore.swift for the code that reads/writes it):
//
//   cozyHouses/{CODE}                         name, ownerID, members:[uid], memberNames:{uid:name}, maxPlayers
//   cozyHouses/{CODE}/rooms/living            kind:"shared",  theme, gridCols, gridRows, wallRows, loftRows, blocked:[uid]
//   cozyHouses/{CODE}/rooms/bedroom_{uid}     kind:"bedroom", ownerID, theme, gridCols, gridRows, wallRows, loftRows, editors:[uid]
//   cozyHouses/{CODE}/rooms/{room}/items/{id} type, surface, col, row, rotation, placedBy, lastEditor, updatedAt
//   cozyHouses/{CODE}/presence/{uid}          name, roomID, activity, updatedAt

enum RoomKind: String {
    case shared     // co-op: every member can edit (the living room; later kitchen, garden...)
    case bedroom    // personal: only the owner edits, others can visit
}

struct House: Equatable {
    var id: String                      // the 6-letter code
    var name: String
    var ownerID: String
    var members: [String]               // player ids, in join order
    var memberNames: [String: String]   // player id -> nickname
    var maxPlayers: Int

    func name(of uid: String) -> String { memberNames[uid] ?? "Player" }
    var ownerName: String { name(of: ownerID) }
    var isFull: Bool { members.count >= maxPlayers }
}

struct Room: Identifiable, Equatable {
    let id: String
    var kind: RoomKind
    var ownerID: String                 // bedroom owner ("" for shared rooms)
    var name: String                    // only used for shared rooms; bedrooms are named after the owner
    var theme: String
    var grid: GridSize                  // floor grid
    var wallRows: Int                   // height of the wall grids, in cells
    var loftRows: Int                   // depth of the upper deck (0 = none)
    var order: Double                   // sort order in the room tabs
    var editors: [String] = []          // bedrooms: other players the owner let decorate
    var blocked: [String] = []          // shared rooms: players the house owner took decorating away from

    /// Bedroom: its owner plus anyone they added. Shared room: every member except blocked ones.
    /// (The house owner can always edit shared rooms; HouseStore.canEdit adds that.)
    func canEdit(by uid: String) -> Bool {
        switch kind {
        case .shared: return !blocked.contains(uid)
        case .bedroom: return ownerID == uid || editors.contains(uid)
        }
    }
}

/// Where in a room an item sits. Each surface has its own grid.
///   floor: lower deck, cols x rows, col 0 = left, row 0 = against the back wall
///   loft:  upper deck along the back wall, cols x loftRows, same directions as the floor
///   back:  wall facing you, cols x wallRows, col 0 = left, row 0 = top (at the ceiling)
///   left / right: side walls, rows x wallRows, col 0 = back corner (grows toward you), row 0 = top
enum Surface: String, CaseIterable {
    case floor, loft, back, left, right

    var isWall: Bool { self == .back || self == .left || self == .right }
}

/// One piece of furniture placed in a room.
/// (col, row) is the TOP-LEFT cell it covers on its surface's grid.
struct PlacedItem: Identifiable, Equatable {
    let id: String
    var roomID: String
    var type: String                    // ItemDefinition.id
    var surface: Surface
    var col: Int
    var row: Int
    var rotation: Int                   // 0...3, quarter turns clockwise
    var lastEditor: String

    var definition: ItemDefinition { ItemCatalog.item(type) ?? ItemCatalog.unknown }

    /// Cells covered, taking rotation into account (90°/270° swap width and height).
    var footprint: GridSize { Self.footprint(of: definition, rotation: rotation) }

    static func footprint(of def: ItemDefinition, rotation: Int) -> GridSize {
        rotation % 2 == 0 ? def.footprint : GridSize(cols: def.footprint.rows, rows: def.footprint.cols)
    }
}

/// "Where is everybody?" One document per player. Used to show other players
/// walking around the room you're in, like NPCs.
struct PlayerPresence: Identifiable, Equatable {
    let id: String                      // player id
    var name: String
    var roomID: String
    var activity: String                // "decorating", "visiting", ... free text for now
    var updatedAt: Date

    var isOnline: Bool { Date().timeIntervalSince(updatedAt) < GameConfig.presenceTimeout }
}

struct GridPoint: Equatable, Hashable {
    var col: Int
    var row: Int
}
