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

    /// Can a player live in several treehouses (tap the tree's name for "My treehouses": switch trees, build or join
    /// another)? Off for the first launch (Shannon, 15 Nov): one tree each. The screen is UI/LobbyView.swift; set
    /// this to true to bring it back. Changing your character lives in House settings either way.
    static let multipleTrees = false

    /// What's waiting in your storage when you first move into a treehouse. Empty since 15 Nov: your room starts
    /// furnished instead (Treehouse.starterRoom, the "Hangout deck").
    static let welcomeGift: [String] = []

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

    /// Debug builds only: launch with `-cleanUI` to hide the bottom bar and the Decorate button (and the tree's room for
    /// the bar), for screenshots that layout mockups are drawn on (ios-dev-class-final/tools/make_nav_options.py).
    static var cleanUI: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("-cleanUI")
        #else
        return false
        #endif
    }

    /// A finished chore turns up again after this long (the HTML game's demo used 2 minutes as a stand-in for
    /// "every few hours").
    static let choreBack: TimeInterval = 2 * 60 * 60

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
