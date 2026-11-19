import Foundation

// Plain game data. No Firebase or SpriteKit in this file, so it's easy to read and test.
//
// Firestore layout (see HouseStore.swift for the code that reads/writes it):
//
//   cozyHouses/{CODE}                         name, ownerID, members:[uid], memberNames:{uid:name}, maxPlayers
//   cozyHouses/{CODE}/rooms/living|cafe|nook  kind:"shared",  name, theme, gridCols, gridRows, wallRows, loftRows, blocked:[uid]
//   cozyHouses/{CODE}/rooms/bedroom_{uid}     kind:"bedroom", ownerID, theme, gridCols, gridRows, wallRows, loftRows, editors:[uid]
//   cozyHouses/{CODE}/rooms/{room}/items/{id} type, surface, col, row, rotation, placedBy, lastEditor, updatedAt
//
// `theme` holds which treehouse room picture the room uses ("deck", "cafe", "hollow", "pod",
// "cottage", "basket"; see Treehouse.swift). Items: `rotation` 0 = as drawn, 1 = flipped left to right.
//   cozyHouses/{CODE}/presence/{uid}          name, roomID, activity, updatedAt, look:{skin, hair, ...} (see AvatarLook)
//   cozyHouses/{CODE}/players/{uid}           coins, bag:{pieceID: count}   (your coins and storage, see Wallet)
//                                             + gifts, opened, cafeBag      (gifts between players, see Gifts.swift)

enum RoomKind: String {
    case shared     // co-op: every member can edit (the big deck, the café, the reading nook)
    case bedroom    // personal: only the owner edits, others can visit
}

struct House: Equatable {
    var id: String                      // the house code: 4 digits (6 letters/digits for houses made earlier)
    var name: String
    var ownerID: String
    var members: [String]               // player ids, in join order
    var memberNames: [String: String]   // player id -> nickname
    var maxPlayers: Int
    var treeBg: String = Treehouse.defaultTreeBackground   // the home tree's background (Treehouse.treeBackgrounds)

    func name(of uid: String) -> String { memberNames[uid] ?? "Player" }
    var ownerName: String { name(of: ownerID) }
    var isFull: Bool { members.count >= maxPlayers }
}

struct Room: Identifiable, Equatable {
    let id: String
    var kind: RoomKind
    var ownerID: String                 // bedroom owner ("" for shared rooms)
    var name: String                    // only used for shared rooms; bedrooms are named after the owner
    var theme: String                   // treehouse room picture (see Treehouse.viewID)
    var grid: GridSize                  // floor grid (7 x 8 squares of 0.5 m)
    var wallRows: Int                   // rows of the back-wall grid for hanging things
    var loftRows: Int                   // unused by the treehouse rooms (always 0); kept for old rooms
    var order: Double                   // sort order in the room tabs
    var space: String = ""              // bedrooms: the "kind of space" its owner switched to ("" = as painted)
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
///   floor: cols x rows, col 0 = left, row 0 = the FRONT row (nearest you), rows grow toward the back
///   back:  wall facing you, cols x wallRows, col 0 = left, row 0 = top
///   loft / left / right: only in rooms made by the old stage version; not drawn any more
enum Surface: String, CaseIterable {
    case floor, loft, back, left, right

    var isWall: Bool { self == .back || self == .left || self == .right }
}

/// One piece of furniture placed in a room.
/// (col, row) is the front-left square it covers (wall pieces: the spot they hang at).
struct PlacedItem: Identifiable, Equatable {
    let id: String
    var roomID: String
    var type: String                    // ItemDefinition.id
    var surface: Surface
    var col: Int
    var row: Int
    var rotation: Int                   // 0 = as drawn, 1 = flipped left to right (Firestore field name kept)
    var placedBy: String = ""           // player id of whoever put it in the room
    var lastEditor: String

    var definition: ItemDefinition { ItemCatalog.item(type) ?? ItemCatalog.unknown }

    var isFlipped: Bool { rotation % 2 == 1 }

    /// Squares covered. Flipping doesn't change them (the pictures are front views).
    var footprint: GridSize { definition.footprint }
}

/// A player's coins and storage in one house (cozyHouses/{CODE}/players/{uid}).
/// `bag` = furniture you own that isn't in a room (piece id -> how many), plus "k_<kind>" for
/// kinds of space you bought. Buying puts a piece in the bag, placing it takes it out,
/// "Put away" puts it back. Nothing is ever deleted.
struct Wallet: Equatable {
    var coins: Int
    var bag: [String: Int] = [:]

    func count(_ key: String) -> Int { bag[key] ?? 0 }
}

/// "Where is everybody?" One document per player. Used to show other players
/// walking around the room you're in, like NPCs.
struct PlayerPresence: Identifiable, Equatable {
    let id: String                      // player id
    var name: String
    var roomID: String
    var activity: String                // "overview", "visiting", or "decorating" (Decorate is open right now)
    var updatedAt: Date
    var look: AvatarLook? = nil         // the character they made (nil: made before the character creator)

    var isOnline: Bool { Date().timeIntervalSince(updatedAt) < GameConfig.presenceTimeout }
}

struct GridPoint: Equatable, Hashable {
    var col: Int
    var row: Int
}
