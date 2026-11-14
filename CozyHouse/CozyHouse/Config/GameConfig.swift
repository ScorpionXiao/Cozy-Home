import Foundation

/// Every number you might want to tweak lives here. The art and the room cameras
/// come from Shannon's treehouse design instead (see Treehouse.swift / treehouse_catalog.json).
enum GameConfig {
    /// Firestore top-level collection. Separate from the prototype's "houses",
    /// so old test data can't break the real game.
    static let housesCollection = "cozyHouses"

    /// How many players a new house allows. The tree picture has 3 personal rooms
    /// (peach pod, cottage, basket nook), so 3 for now; a 4th needs a 4th pod painted on the tree.
    static let defaultMaxPlayers = 3
    static let maxPlayersLimit = 3          // firestore.rules allow up to 8

    /// What's waiting in your storage when you first move into a treehouse (your room starts empty).
    static let welcomeGift = ["st_bed_coral", "st_rug_ring", "st_beanbag_mustard", "s_snake", "floorlamp"]

    /// Shared rooms every house gets: (room id, picture, name). "living" keeps its old id
    /// so houses made before the treehouse art still have their shared room.
    static let sharedRooms: [(id: String, view: String, name: String)] = [
        ("living", "deck", "The big deck"),
        ("cafe", "cafe", "The café"),
        ("nook", "hollow", "The reading nook"),
    ]

    /// Back-wall grid for hanging things: rows counted down from `wallTop` metres,
    /// `wallStep` metres apart. Must stay <= 20 rows (firestore.rules).
    static let wallRows = 20
    static let wallTop = 5.4
    static let wallStep = 0.25

    /// A player counts as "in the house" if their presence was updated this recently.
    static let presenceTimeout: TimeInterval = 180
    /// How often the app refreshes your own presence while it's open.
    static let presenceHeartbeat: TimeInterval = 60

    /// Room id of the big deck (the first shared room). Bedrooms use "bedroom_<playerID>".
    static let livingRoomID = "living"
    static func bedroomID(for uid: String) -> String { "bedroom_\(uid)" }
}

struct GridSize: Equatable, Hashable {
    var cols: Int
    var rows: Int
}
