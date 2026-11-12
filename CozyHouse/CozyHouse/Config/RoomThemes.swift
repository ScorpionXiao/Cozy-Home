import Foundation

/// How a room looks. Each room document stores a theme id, so later every
/// bedroom can pick its own wallpaper/floor.
///
/// ART: add a background image to Assets.xcassets named like `backgroundImage`
/// (e.g. "room_living"). It covers the whole stage: ceiling, back wall, side walls
/// and floor. The loft, railing and stairs are separate images on the same canvas
/// ("room_living_loft", "room_living_railing", "room_living_stairs") because furniture
/// goes in front of and behind them. Draw them on top of ArtTemplates/room_template.png.
/// Until they exist, flat colors are drawn.
struct RoomTheme {
    let id: String
    var floorColor: String          // hex
    var floorAltColor: String       // checkerboard color, makes the grid readable
    var wallColor: String           // back wall; side walls are drawn a bit darker
    var woodColor: String           // loft, railing, stairs, ceiling beams
    var backgroundImage: String     // asset name
}

enum RoomThemes {
    static let all: [RoomTheme] = [
        RoomTheme(id: "living",  floorColor: "#D9BF9F", floorAltColor: "#CFB393", wallColor: "#C8D9B0", woodColor: "#9C6B4E", backgroundImage: "room_living"),
        RoomTheme(id: "bedroom", floorColor: "#C9D6CF", floorAltColor: "#BCCBC3", wallColor: "#E8D9C0", woodColor: "#A47148", backgroundImage: "room_bedroom"),
    ]

    static func theme(_ id: String) -> RoomTheme {
        all.first { $0.id == id } ?? all[0]
    }
}
