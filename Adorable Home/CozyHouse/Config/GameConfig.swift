import Foundation

/// Every number you might want to tweak lives here.
enum GameConfig {
    /// Firestore top-level collection. Separate from the prototype's "houses",
    /// so old test data can't break the real game.
    static let housesCollection = "cozyHouses"

    /// How many players a new house allows. The owner can raise it later in
    /// House settings (up to `maxPlayersLimit`); every new player automatically
    /// gets their own bedroom.
    static let defaultMaxPlayers = 2
    static let maxPlayersLimit = 8          // must match the limit in firestore.rules

    /// Floor grid of each room type, in cells (columns x rows). Rows go from the
    /// back wall (row 0) to the front of the stage. Saved into the room document when
    /// the room is created, so changing these only affects rooms created afterwards.
    static let livingRoomGrid = GridSize(cols: 8, rows: 6)
    static let bedroomGrid = GridSize(cols: 8, rows: 6)
    /// Depth of the loft (upper deck) along the back wall, in rows. 0 = no loft.
    static let loftRows = 3
    /// Rows of the wall grids (back + side walls), counted down from the ceiling.
    static let wallGridRows = 11

    // Stage camera (see Game/StageProjection.swift). Safe to change any time: it only
    // changes how rooms are drawn, not the saved data. Heights are in cells.
    /// How big the back wall looks compared to the front opening (1 = no perspective).
    static let stageBackScale: CGFloat = 0.58
    /// Eye height of the camera. Higher = you see more floor and loft, less ceiling.
    static let stageCameraHeight: CGFloat = 10
    /// Floor to ceiling. Should equal wallGridRows.
    static let stageRoomHeight: CGFloat = 11
    /// Height of the loft floor above the main floor.
    static let stageLoftHeight: CGFloat = 4.8
    static let stageLoftThickness: CGFloat = 0.35
    /// Height of the loft's railing.
    static let stageRailingHeight: CGFloat = 0.9
    /// Stairs from the floor up to the loft: along the left wall, `stairsWidth` cells wide,
    /// from the front of the room back to the loft. Furniture can't be placed on them.
    static let stairsWidth = 1

    /// Width of one grid cell at the FRONT of the stage, in SpriteKit units.
    /// The whole room is scaled to fit the screen afterwards, so this only sets
    /// the scale art is drawn at (see ArtTemplates/ and the README).
    static let cellSize: CGFloat = 64

    /// Space between the room and the screen edge, in screen points.
    static let roomMargin: CGFloat = 0

    /// A player counts as "in the house" if their presence was updated this recently.
    static let presenceTimeout: TimeInterval = 180
    /// How often the app refreshes your own presence while it's open.
    static let presenceHeartbeat: TimeInterval = 60

    /// Room id of the shared living room. Bedrooms use "bedroom_<playerID>".
    static let livingRoomID = "living"
    static func bedroomID(for uid: String) -> String { "bedroom_\(uid)" }
}

struct GridSize: Equatable, Hashable {
    var cols: Int
    var rows: Int
}
