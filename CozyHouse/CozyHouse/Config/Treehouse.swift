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

    /// "peach pod", "cottage"... or the kind's name once the owner switched ("acorn hideaway").
    static func label(for room: Room) -> String {
        if let kind = kind(of: room) { return kind.name.lowercased() }
        return roomInfo(forView: viewID(for: room))?.label ?? "room"
    }

    /// The camera/picture of a room. Room documents store the view id in their `theme` field.
    /// Rooms made by older app versions ("living", "bedroom") fall back to the deck and the pod.
    static func viewID(for room: Room) -> String {
        if catalog.views[room.theme] != nil { return room.theme }
        return room.kind == .shared ? "deck" : (bedroomViews.first ?? "pod")
    }

    static func view(for room: Room) -> TreeCatalog.View {
        let base = catalog.views[viewID(for: room)] ?? catalog.views.values.first!
        guard let kind = kind(of: room), !kind.inside.isEmpty else { return base }
        return TreeCatalog.View(img: kind.inside, zoom: base.zoom, cx: base.cx, cy: base.cy, u: base.u,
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

    // MARK: A growing tree
    //
    // A new treehouse is drawn from the "empty" tree picture (same tree, same decks, but only the
    // peach pod, the big deck and the café built). When a room is in use, its part of the full
    // picture is shown on top, so a friend moving in makes their room appear on the tree.

    /// The tree before friends move in (Assets.xcassets/Treehouse).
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
    static func wallY(row: Int) -> Double { GameConfig.wallTop - Double(row) * GameConfig.wallStep }
    static func wallCol(x: Double) -> Int { Int(((x - grid.x0) / grid.g - 0.5).rounded()) }
    static func wallRow(y: Double) -> Int { Int(((GameConfig.wallTop - y) / GameConfig.wallStep).rounded()) }

    // MARK: Starting furniture

    /// The design's starting furniture for a room picture, as Firestore item fields.
    /// Positions in metres are turned into squares with the formulas from TreehouseV3/README.md.
    static func starterItems(forView view: String) -> [[String: Any]] {
        guard let info = roomInfo(forView: view), let list = catalog.starters[info.id] else { return [] }
        return list.compactMap { s -> [String: Any]? in
            guard let p = catalog.pieces[s.piece] else { return nil }
            var col: Int, row: Int, surface: Surface
            if p.kind == "wall" {
                surface = .back
                col = wallCol(x: s.x)
                row = wallRow(y: s.y ?? 2.4)
            } else {
                surface = .floor
                let z = s.z ?? 0
                col = Int(((s.x - grid.x0) / grid.g - Double(p.cols) / 2).rounded())
                row = p.kind == "rug"
                    ? Int(((z - grid.z0) / grid.g - Double(p.rows) / 2).rounded())
                    : Int(((z - grid.z0 - grid.inset) / grid.g).rounded())
            }
            let wall = surface == .back
            col = min(max(col, 0), grid.cols - (wall ? 1 : p.cols))
            row = min(max(row, 0), wall ? GameConfig.wallRows - 1 : grid.rows - p.rows)
            return ["type": s.piece, "surface": surface.rawValue, "col": col, "row": row,
                    "rotation": s.flip ? 1 : 0]
        }
    }
}
