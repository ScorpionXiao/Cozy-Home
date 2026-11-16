import Foundation
import CoreGraphics

/// Shannon's treehouse v3 design, loaded from `treehouse_catalog.json` (a copy of
/// TreehouseV3/catalog.json). Every number of the design lives in that file: the room pictures and
/// their cameras, the furniture (size, squares, price), the Store aisles, the starting furniture
/// of each room, and where the rooms sit on the tree picture. To change the design, replace the
/// JSON with a newer export from Shannon's tools; no code changes needed unless new fields appear.
///
/// Picture names (all in Assets.xcassets/Treehouse):
///   c2bg_tree_mixed           the home screen tree
///   c2bg_<room>               one finished picture per room (see `views`)
///   c2_* / c2s_*              furniture and characters (see `pieces` and `looks`)
///   c2bg_kind_* / c2s_kind_*  the "kinds of space" sold in the Store (not used yet)
struct TreeCatalog: Decodable {
    struct Grid: Decodable {
        let x0: Double          // left edge of the floor, metres (camera at x = 0)
        let z0: Double          // front edge of the floor, metres (z grows away from you)
        let cols: Int
        let rows: Int
        let g: Double           // size of one square, metres
        let inset: Double       // furniture stands this far behind the front edge of its squares
        let wallZ: Double       // where wall pieces hang (the back wall)
        let wallX: Double       // half the room's width, for keeping wall pieces inside
        let sceneW: Double      // drawing space all cameras use (1024 x 1790)
        let sceneH: Double
    }

    /// One room picture and the camera fitted to its floorboards.
    struct View: Decodable {
        let img: String
        let zoom: Double
        let cx: Double
        let cy: Double
        let u: Double
        let cam: Double
        let camY: Double
        let blocked: [String]   // "col,row" squares nothing can stand on (the café counter)
    }

    struct RoomInfo: Decodable {
        let id: String          // home1/home2/home3 (bedrooms), deck, cafe, nook (shared)
        let view: String
        let shared: Bool
        let label: String
    }

    struct Spot: Decodable {
        let r: [Double]         // tap area x0, y0, x1, y1 in tree-picture pixels
        let p: [Double]         // name plaque
        let s: [[Double]]       // where people stand
        let k: Double           // size of the people standing there
    }

    struct Tree: Decodable {
        let img: String
        let w: Double
        let h: Double
        let spots: [String: Spot]
    }

    struct Look: Decodable {
        let id: String          // picture name
        let name: String
        let w: Double           // real width, metres
    }

    struct Piece: Decodable {
        let name: String
        let kind: String        // floor | rug | wall
        let price: Int
        let w: Double           // real width, metres
        let img: String
        let cols: Int
        let rows: Int
        /// Optional [col, row] where a new one goes first (Shannon, 15 Nov: railing pieces start on the railing, the
        /// fairy door at the foot of the trunk). Wall rows count down from wallTop; row 16 sits on the top rail.
        let at: [Int]?
    }

    struct Aisle: Decodable {
        let name: String
        let icon: String
        let pieces: [String]
    }

    struct Starter: Decodable {
        let piece: String
        let x: Double
        let flip: Bool
        let y: Double?          // wall pieces: height on the back wall
        let z: Double?          // floor pieces: distance from the front
    }

    let grid: Grid
    let views: [String: View]
    let rooms: [RoomInfo]
    let tree: Tree
    let looks: [Look]
    let startCoins: Int
    let pieces: [String: Piece]
    let aisles: [Aisle]
    let starters: [String: [Starter]]
}

enum Treehouse {
    static let catalog: TreeCatalog = {
        guard let url = Bundle.main.url(forResource: "treehouse_catalog", withExtension: "json"),
              let data = try? Data(contentsOf: url) else {
            fatalError("treehouse_catalog.json is missing from the app bundle (it lives in CozyHouse/Config)")
        }
        do {
            return try JSONDecoder().decode(TreeCatalog.self, from: data)
        } catch {
            fatalError("treehouse_catalog.json can't be read: \(error)")
        }
    }()

    static var grid: TreeCatalog.Grid { catalog.grid }

    /// Furniture is drawn at this fraction of the design's size (with matching squares and wall heights). 1 = the
    /// treehouse v3 design's proportions, which Shannon chose to keep (14 Nov, 11 PM, after trying 0.516, where a
    /// loveseat came out shorter than the characters). Applied as the catalog is read (ItemCatalog, wallY, starterItems).
    static let furnitureScale = 1.0

    /// Squares a piece covers at furnitureScale: about that fraction of the design's squares, never fewer than its
    /// shrunken width needs.
    static func footprint(of p: TreeCatalog.Piece) -> GridSize {
        guard p.kind != "wall" else { return GridSize(cols: 1, rows: 1) }
        let f = furnitureScale
        guard f < 1 else { return GridSize(cols: max(p.cols, 1), rows: max(p.rows, 1)) }      // as designed
        let cols = max(1, Int((Double(p.cols) * f).rounded()), Int((p.w * f / grid.g - 0.1).rounded(.up)))
        let rows = max(1, Int((Double(p.rows) * f).rounded()))
        return GridSize(cols: cols, rows: rows)
    }

    /// Bedroom pictures in the order new players get them (peach pod, cottage, basket nook).
    static var bedroomViews: [String] { catalog.rooms.filter { !$0.shared }.map(\.view) }

    // MARK: Kinds of space
    //
    // The Store's "Spaces" aisle (from the v3 demo; these aren't in catalog.json). A kind is bought
    // once and stays yours. In your own room, Decorate → Space switches to it: the room picture and
    // its outside on the tree change, the furniture stays put (every inside shares the pod's floor and camera).

    struct Kind: Identifiable, Equatable {
        let id: String          // stored in the room's `space` field and, as "k_<id>", in the wallet
        let name: String
        let price: Int          // 0 = the room you start with
        let outside: String     // picture of its outside (Store card, tree)
        let inside: String      // room picture ("" = the room's own picture)
        var bagKey: String { "k_" + id }
    }

    static let kinds: [Kind] = [
        // The three rooms painted on the original tree. Since 14 Nov (Shannon) every player starts on a bare deck
        // and saves up for one of these, or any space below.
        Kind(id: "pod", name: "Peach Pod", price: 300, outside: "c2s_kind_pod", inside: "c2bg_in_pod"),
        Kind(id: "cottage", name: "Cottage", price: 300, outside: "c2s_kind_cottage", inside: "c2bg_room_lisa"),
        Kind(id: "basket", name: "Basket Nook", price: 300, outside: "c2s_kind_basket", inside: "c2bg_in_basket"),
        Kind(id: "acorn", name: "Acorn Hideaway", price: 300, outside: "c2s_kind_acorn", inside: "c2bg_kind_acorn"),
        Kind(id: "patchwork", name: "Patchwork Pavilion", price: 300, outside: "c2s_kind_patchwork", inside: "c2bg_kind_patchwork"),
        Kind(id: "rainy", name: "Rainy-Day Cabin", price: 300, outside: "c2s_kind_rainy", inside: "c2bg_kind_rainy"),
        Kind(id: "mushroom", name: "Mushroom Lodge", price: 600, outside: "c2s_kind_mushroom", inside: "c2bg_kind_mushroom"),
        Kind(id: "lantern", name: "Lantern House", price: 600, outside: "c2s_kind_lantern", inside: "c2bg_kind_lantern"),
        Kind(id: "windmill", name: "Little Windmill", price: 600, outside: "c2s_kind_windmill", inside: "c2bg_kind_windmill"),
        Kind(id: "snail", name: "Snail-Shell Retreat", price: 1000, outside: "c2s_kind_snail", inside: "c2bg_kind_snail"),
        Kind(id: "star", name: "Starglass Observatory", price: 1000, outside: "c2s_kind_star", inside: "c2bg_kind_star"),
        Kind(id: "boat", name: "Paper Boat Berth", price: 1000, outside: "c2s_kind_boat", inside: "c2bg_kind_boat"),
    ]

    /// The kind a room was switched to, if any.
    static func kind(of room: Room) -> Kind? {
        room.space.isEmpty ? nil : kinds.first { $0.id == room.space }
    }

    /// A player's own room before they've built anything on it (Shannon, 14 Nov, 11:25 PM): exactly the big deck as
    /// it looks today: its picture (the big tree in the middle, the railing, the deck's edge and the trunk below)
    /// and its camera, so characters, furniture and the railing are the same size as on the big deck.
    /// Both are copies, so the bare decks stay like this when the big deck is redesigned.
    /// The picture is the big deck's c2bg_nook_flat from 13 Nov (ios-dev-class-final/tools/make_tree_decks.py).
    static let bareDeckPicture = "c2bg_in_deck"
    static let bareDeckView = TreeCatalog.View(img: bareDeckPicture, zoom: 1, cx: 512, cy: 329.8, u: 239.82,
                                               cam: 7.167, camY: 4.072, blocked: [])
    static let bareDeckLabel = "deck"
    /// How many floor rows the bare deck has. 8 = all of them, as designed (Shannon, 14 Nov, 11 PM). A shallower
    /// deck (5, with its railing on the back of row 5) was tried and set aside; its picture can be rebuilt with
    /// ios-dev-class-final/tools/make_tree_decks.py (SHORT_DECK = True) if it's wanted again.
    static let bareDeckRows = 8

    /// Every new player's room starts furnished (Shannon, 15 Nov: laying out a room from scratch can be overwhelming):
    /// the "Hangout deck", plain pieces in a sensible layout, so there's something to enjoy on day one and plenty to
    /// upgrade. Everything can still be moved, swapped or put away. (piece, col, row, on the trunk?) on the 7 x 8 grid;
    /// checked by ios-dev-class-final/tools/make_room_layout_options.py (HANGOUT 'back_left'): no overlaps, nothing
    /// cut off on screen.
    static let starterRoom: [(piece: String, col: Int, row: Int, wall: Bool)] = [
        ("st_bed_coral", 0, 5, false),       // the coral bed, back left by the railing
        ("st_lamp_ochre", 6, 6, false),      // a warm lamp, back right
        ("st_rug_woven", 2, 1, false),       // a woven rug in front
        ("coffeetable", 3, 2, false),        // a low table on it
        ("cushion", 2, 2, false),            // two floor cushions for friends
        ("cushion", 5, 2, false),
        ("st_pothos", 6, 3, false),          // a plant on a stand
        ("shelf", 3, 10, true),              // a little shelf on the trunk
    ]

    /// starterRoom as Firestore item fields.
    static var starterRoomItems: [[String: Any]] {
        starterRoom.filter { ItemCatalog.item($0.piece) != nil }.map {
            ["type": $0.piece, "surface": ($0.wall ? Surface.back : Surface.floor).rawValue, "col": $0.col, "row": $0.row,
             "rotation": 0]
        }
    }

    /// A player's room they haven't built a space on yet.
    static func isBareDeck(_ room: Room) -> Bool { room.kind == .bedroom && kind(of: room) == nil }

    /// The part of a room's floor grid that's really floor: the whole grid, or the front rows of a bare deck.
    /// (Rooms keep their 7 x 8 grid in Firebase; the rows behind the railing just aren't used.)
    static func floorGrid(for room: Room) -> GridSize {
        isBareDeck(room) ? GridSize(cols: room.grid.cols, rows: min(bareDeckRows, room.grid.rows)) : room.grid
    }

    /// "deck" for a player's room they haven't built on yet, else the kind's name ("acorn hideaway");
    /// a shared room's label from the catalog ("The big deck").
    static func label(for room: Room) -> String {
        if let kind = kind(of: room) { return kind.name.lowercased() }
        if room.kind == .bedroom { return bareDeckLabel }
        return roomInfo(forView: viewID(for: room))?.label ?? "room"
    }

    /// The camera/picture of a room. Room documents store the view id in their `theme` field.
    /// Rooms made by older app versions ("living", "bedroom") fall back to the deck and the pod.
    static func viewID(for room: Room) -> String {
        if catalog.views[room.theme] != nil { return room.theme }
        return room.kind == .shared ? "deck" : (bedroomViews.first ?? "pod")
    }

    static func view(for room: Room) -> TreeCatalog.View {
        if isBareDeck(room) { return bareDeckView }
        let base = catalog.views[viewID(for: room)] ?? catalog.views.values.first!
        let picture: String
        if let kind = kind(of: room), !kind.inside.isEmpty {
            picture = kind.inside
        } else {
            return base
        }
        return TreeCatalog.View(img: picture, zoom: base.zoom, cx: base.cx, cy: base.cy, u: base.u,
                                cam: base.cam, camY: base.camY, blocked: base.blocked)
    }

    /// The catalog's room entry for a view: its tree spot id ("home1", "deck"...) and label.
    static func roomInfo(forView view: String) -> TreeCatalog.RoomInfo? {
        catalog.rooms.first { $0.view == view }
    }

    static func blockedCells(for room: Room) -> Set<GridPoint> {
        Set(view(for: room).blocked.compactMap { key in
            let parts = key.split(separator: ",").compactMap { Int($0) }
            return parts.count == 2 ? GridPoint(col: parts[0], row: parts[1]) : nil
        })
    }

    // MARK: The tree
    //
    // Since 14 Nov (Shannon) the tree is drawn with a bare deck at each of the three players' spots
    // (c2bg_tree_decks: the full tree with the peach pod, cottage and basket nook painted out). A player's
    // room is that bare deck until they buy a space in the Store and switch to it in Decorate → Space;
    // then the space's outside stands on their deck (HouseOverviewView.kindOutside).
    //
    // The older "growing" tree (the empty tree, with each room's part of the full tree laid on top when someone
    // lived there) is still supported: if the decks picture is missing, the empty picture and grownAreas are used.

    /// The tree before anyone has built anything (Assets.xcassets/Treehouse).
    static let decksTreePicture = "c2bg_tree_decks"
    static let emptyTreePicture = "c2bg_tree_empty"

    /// Where each of those rooms is painted, by tree spot: [left, top, right, bottom] in the tree
    /// picture's own pixels (1024 x 2685). Everything that differs between the two pictures is inside.
    static let grownAreas: [String: [Double]] = [
        "home2": [-10, 1405, 465, 1855],        // the cottage
        "home3": [560, 935, 965, 1385],         // the basket nook
        "nook": [35, 585, 450, 1025],           // the reading nook
    ]

    /// Character picture for the n-th member of a house (Sunny, Cardigan, Beanie, then around again).
    static func look(forMemberIndex i: Int) -> TreeCatalog.Look {
        catalog.looks[((i % catalog.looks.count) + catalog.looks.count) % catalog.looks.count]
    }

    // MARK: Wall positions
    //
    // Wall pieces hang anywhere on the back wall in the design. To fit Firestore's grid fields
    // (and the published rules), they're stored on a grid: `col` across (same columns as the
    // floor) and `row` down from the top, in steps of `wallStep` metres.

    static func wallX(col: Int) -> Double { grid.x0 + (Double(col) + 0.5) * grid.g }
    /// Height on the wall, in metres, of a stored row. Rows are counted in the design's metres and then shrunk by
    /// furnitureScale, so pieces hang at heights that suit the smaller furniture.
    static func wallY(row: Int) -> Double { (GameConfig.wallTop - Double(row) * GameConfig.wallStep) * furnitureScale }
    static func wallCol(x: Double) -> Int { Int(((x - grid.x0) / grid.g - 0.5).rounded()) }
    /// The row for a height in the design's metres (the catalog's starting furniture).
    static func wallRow(y: Double) -> Int { Int(((GameConfig.wallTop - y) / GameConfig.wallStep).rounded()) }

    // MARK: Starting furniture

    /// The design's starting furniture for a room picture, as Firestore item fields.
    /// Positions in metres are turned into squares with the formulas from TreehouseV3/README.md.
    static func starterItems(forView view: String) -> [[String: Any]] {
        guard let info = roomInfo(forView: view), let list = catalog.starters[info.id] else { return [] }
        return list.compactMap { s -> [String: Any]? in
            guard let p = catalog.pieces[s.piece] else { return nil }
            let size = footprint(of: p)
            var col: Int, row: Int, surface: Surface
            if p.kind == "wall" {
                surface = .back
                col = wallCol(x: s.x)
                row = wallRow(y: s.y ?? 2.4)
            } else {
                surface = .floor
                let z = s.z ?? 0
                col = Int(((s.x - grid.x0) / grid.g - Double(size.cols) / 2).rounded())
                row = p.kind == "rug"
                    ? Int(((z - grid.z0) / grid.g - Double(size.rows) / 2).rounded())
                    : Int(((z - grid.z0 - grid.inset) / grid.g).rounded())
            }
            let wall = surface == .back
            col = min(max(col, 0), grid.cols - (wall ? 1 : size.cols))
            row = min(max(row, 0), wall ? GameConfig.wallRows - 1 : grid.rows - size.rows)
            // Nudge it toward the middle until none of it is cut off at the side of a phone's screen.
            if let def = ItemCatalog.item(s.piece), let v = catalog.views[view] {
                let camera = RoomCamera(view: v), middle = (grid.cols - (wall ? 1 : size.cols)) / 2
                while !GridLogic.onScreen(def, at: GridPoint(col: col, row: row), on: surface, camera: camera), col != middle {
                    col += col < middle ? 1 : -1
                }
            }
            return ["type": s.piece, "surface": surface.rawValue, "col": col, "row": row,
                    "rotation": s.flip ? 1 : 0]
        }
    }
}
