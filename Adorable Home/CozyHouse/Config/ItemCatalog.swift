import Foundation

/// What can be drawn on the floor. Items on different layers may overlap
/// (e.g. a sofa on top of a rug); items on the same layer may not.
enum ItemLayer: String, CaseIterable {
    case rug      // flat on the floor, drawn under everything else
    case floor    // furniture standing on the floor
    case wall     // hangs on a wall (back, left or right); can't be rotated
}

enum PlaceholderShape {
    case box, rounded, circle
}

/// One kind of item (a "sofa", not one particular sofa in a room).
///
/// ART: when the artists deliver an image, add it to Assets.xcassets with the
/// name in `spriteName` (default "item_<id>", e.g. "item_sofa"). The game uses
/// it automatically; until then it draws a colored 3D placeholder box.
/// The image is drawn standing on the floor: its bottom edge sits on the item's
/// front edge and its width matches the footprint width (height follows the image).
/// Rotated views: "item_sofa_1" (turned 90° clockwise, seen from its left side),
/// "item_sofa_2" (seen from the back), "item_sofa_3" (seen from its right side).
/// If those don't exist, the front image is used for every rotation.
struct ItemDefinition: Identifiable, Equatable {
    let id: String                    // stored in Firestore, never rename once used
    let name: String                  // shown in the item palette
    let footprint: GridSize           // cells covered at rotation 0: floor = cols wide x rows deep, wall = cols wide x rows tall
    let height: CGFloat               // how tall it stands, in cells (placeholder box only; 0 = flat like a rug)
    var layer: ItemLayer = .floor
    var placeholderColor: String      // hex, used until art exists
    var placeholderShape: PlaceholderShape = .rounded
    var onlyIn: RoomKind? = nil       // e.g. beds only in bedrooms; nil = any room
    var spriteName: String? = nil     // nil = "item_<id>"

    var assetName: String { spriteName ?? "item_\(id)" }
}

enum ItemCatalog {
    /// Add new furniture here. Order = order in the palette.
    static let all: [ItemDefinition] = [
        ItemDefinition(id: "rug",        name: "Rug",         footprint: GridSize(cols: 3, rows: 2), height: 0, layer: .rug, placeholderColor: "#E8C6A0", placeholderShape: .box),
        ItemDefinition(id: "sofa",       name: "Sofa",        footprint: GridSize(cols: 3, rows: 1), height: 1.1, placeholderColor: "#C97B63"),
        ItemDefinition(id: "armchair",   name: "Armchair",    footprint: GridSize(cols: 1, rows: 1), height: 1.1, placeholderColor: "#D99A6C"),
        ItemDefinition(id: "table",      name: "Table",       footprint: GridSize(cols: 2, rows: 1), height: 0.8, placeholderColor: "#A47148", placeholderShape: .box),
        ItemDefinition(id: "tv",         name: "TV",          footprint: GridSize(cols: 2, rows: 1), height: 1.3, placeholderColor: "#4A4E69", placeholderShape: .box),
        ItemDefinition(id: "bookshelf",  name: "Bookshelf",   footprint: GridSize(cols: 2, rows: 1), height: 2.4, placeholderColor: "#7F5539", placeholderShape: .box),
        ItemDefinition(id: "plant",      name: "Plant",       footprint: GridSize(cols: 1, rows: 1), height: 1.4, placeholderColor: "#6A994E", placeholderShape: .circle),
        ItemDefinition(id: "lamp",       name: "Lamp",        footprint: GridSize(cols: 1, rows: 1), height: 1.8, placeholderColor: "#F2CC8F", placeholderShape: .circle),
        ItemDefinition(id: "bed",        name: "Bed",         footprint: GridSize(cols: 2, rows: 3), height: 0.9, placeholderColor: "#8EA8C3", onlyIn: .bedroom),
        ItemDefinition(id: "desk",       name: "Desk",        footprint: GridSize(cols: 2, rows: 1), height: 1.0, placeholderColor: "#B08968", placeholderShape: .box),
        // Wall items: footprint is width x height on the wall grid.
        ItemDefinition(id: "painting",   name: "Painting",    footprint: GridSize(cols: 2, rows: 1), height: 0, layer: .wall, placeholderColor: "#E9C46A", placeholderShape: .box),
        ItemDefinition(id: "window",     name: "Window",      footprint: GridSize(cols: 2, rows: 2), height: 0, layer: .wall, placeholderColor: "#A8DADC", placeholderShape: .box),
        ItemDefinition(id: "clock",      name: "Clock",       footprint: GridSize(cols: 1, rows: 1), height: 0, layer: .wall, placeholderColor: "#F1FAEE", placeholderShape: .circle),
        ItemDefinition(id: "wallshelf",  name: "Wall Shelf",  footprint: GridSize(cols: 2, rows: 1), height: 0, layer: .wall, placeholderColor: "#9C6644", placeholderShape: .box),
        ItemDefinition(id: "poster",     name: "Poster",      footprint: GridSize(cols: 1, rows: 2), height: 0, layer: .wall, placeholderColor: "#E07A5F", placeholderShape: .box),
    ]

    static func item(_ id: String) -> ItemDefinition? { byID[id] }

    /// Items that can be placed in a room of this kind.
    static func items(for kind: RoomKind) -> [ItemDefinition] {
        all.filter { $0.onlyIn == nil || $0.onlyIn == kind }
    }

    /// Used when a teammate's newer app version placed an item this version doesn't know.
    static let unknown = ItemDefinition(id: "unknown", name: "?", footprint: GridSize(cols: 1, rows: 1), height: 1,
                                        placeholderColor: "#999999", placeholderShape: .box)

    private static let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
}
