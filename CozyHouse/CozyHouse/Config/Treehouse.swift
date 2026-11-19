import Foundation
import CoreGraphics
import UIKit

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
///   c2bg_deck_plaza           the big deck since 16 Nov (Shannon's pick, the "Village plaza"; the campfire circle,
///                             c2bg_deck_campfire, felt small). Its camera in the JSON (views.deck) was fitted here,
///                             not exported: the horizon (cy) from 35 plank seams (2.8 px rms), the grid's back edge
///                             at the trunk's base and its front edge just behind the front lanterns, u kept at the
///                             bedrooms' 268.6 so people and furniture are bedroom-sized, which gives cam 9.618 and
///                             camY 9.073 (a higher camera than the other rooms, like the café mockups). Blocked: the
///                             front corners by the lanterns and flower boxes. Bark matched to c2bg_in_deck.
///                             Source: ios-dev-class-final/assets/raw/big-deck/village-plaza-bark.png.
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
        /// A room with several floors at different heights (the split-level terraces, Shannon 16 Nov). Each floor is a
        /// block of the room's grid (c0, r0, cols, rows) with its own camera, because each terrace in the picture has its
        /// own perspective. Squares of the grid that aren't real floor are in `blocked`. nil = one floor (every other room).
        var floors: [Floor]? = nil
        /// Grid size a NEW room with this picture gets (Firestore fixes a room's grid when it's made). nil = the catalog's.
        var cols: Int? = nil
        var rows: Int? = nil
        /// Fixed places for group sets (the terraces, Shannon 16 Nov: "pick spots only, so that it removes the layout
        /// worry"). When a room has spots, a floor piece can only stand in a free spot it fits, centred in it.
        var spots: [Spot]? = nil

        /// A spot: a block of squares (front-left square c, r; cols across, rows deep) holding one set.
        struct Spot: Decodable, Equatable {
            let c: Int
            let r: Int
            let cols: Int
            let rows: Int

            func fits(_ size: GridSize) -> Bool { size.cols <= cols && size.rows <= rows }

            /// Where a piece of this size stands in the spot: its front-left square (as near the middle as whole
            /// squares allow; it's drawn exactly in the middle, see RoomCamera.anchor).
            func origin(for size: GridSize) -> GridPoint {
                GridPoint(col: c + (cols - size.cols) / 2, row: r + (rows - size.rows) / 2)
            }

            func contains(_ p: GridPoint) -> Bool { p.col >= c && p.col < c + cols && p.row >= r && p.row < r + rows }
        }

        /// One floor of a multi-floor room: its block of squares, where its squares start in its own metres (x0 across
        /// from its camera's middle, z0 from its front), and its camera (same formulas as the room's).
        struct Floor: Decodable {
            let name: String
            let c0: Int
            let r0: Int
            let cols: Int
            let rows: Int
            let x0: Double
            let z0: Double
            let cx: Double
            let cy: Double
            let u: Double
            let cam: Double
            let camY: Double

            func contains(col: Int, row: Int) -> Bool {
                col >= c0 && col < c0 + cols && row >= r0 && row < r0 + rows
            }
        }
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
        /// How wide a bought space's outside is drawn on this deck, in tree pixels (nil: 440 x k, the old tree's).
        /// The forest clearing's decks are small and close together, so their spaces are drawn smaller.
        var o: Double? = nil
        /// Player spots on a tree with bare branches (`Tree.bare`): the x of the trunk's edge next to this spot, in
        /// tree pixels. A hanging space's branch arm grows out of the trunk there, at whatever height its rope needs.
        var t: Double? = nil
        /// Bare trees: where a bought space stands, its bottom middle in tree pixels, on the top of the branch (measured
        /// on the picture, 17 Nov). Nil: the plaque point, like the plain deck.
        var b: [Double]? = nil
    }

    struct Tree: Decodable {
        let img: String
        let w: Double
        let h: Double
        let spots: [String: Spot]
        /// The tree paints only bare branch tips at the player spots (Shannon, 17 Nov: ChatGPT's "swappable
        /// supports"): every player spot then shows a support picture chosen by the space's kind. See
        /// HouseOverviewView.support(...). nil/false = the player decks are painted into the tree (older trees).
        var bare: Bool? = nil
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
        /// Optional: the level this piece unlocks at in the Shop, set by hand (otherwise Progression.unlockLevels works it
        /// out: each aisle's 3 cheapest at level 1, the rest spread up to level 10).
        let unlock: Int?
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
    /// The home screen's tree since 16 Nov (Shannon picked "Forest clearing" from ChatGPT's calmer redesigns): one
    /// screen, 1024 x 1536, filling the phone's height (the sides are cropped; every room is inside the middle 69%).
    /// nil = the tall scrolling `tree`. Onboarding keeps using `tree`, whose crops are measured on that picture.
    var home: Tree? = nil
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

        /// What holds it up on the tree (Shannon, 17 Nov): its own round deck, a branch log, or a rope from a branch.
        /// Its outside picture already includes its deck or log; a hanging one needs a branch arm to hang from.
        enum Support { case deck, log, hanging }

        /// Where people stand on its outside picture (fractions of the picture, feet): at the door, on the floor just
        /// behind the front railing, so they're inside the railing (Shannon, 17 Nov: not outside it). Two places.
        var stand: [CGPoint] {
            switch id {
            case "pod": return [CGPoint(x: 0.30, y: 0.76), CGPoint(x: 0.62, y: 0.76)]
            case "cottage": return [CGPoint(x: 0.62, y: 0.75), CGPoint(x: 0.32, y: 0.75)]
            case "basket": return [CGPoint(x: 0.50, y: 0.71), CGPoint(x: 0.34, y: 0.71)]
            case "acorn": return [CGPoint(x: 0.33, y: 0.79), CGPoint(x: 0.68, y: 0.79)]
            case "patchwork": return [CGPoint(x: 0.44, y: 0.71), CGPoint(x: 0.62, y: 0.71)]
            case "rainy": return [CGPoint(x: 0.26, y: 0.78), CGPoint(x: 0.60, y: 0.78)]
            case "mushroom": return [CGPoint(x: 0.38, y: 0.84), CGPoint(x: 0.62, y: 0.84)]
            case "lantern": return [CGPoint(x: 0.50, y: 0.86), CGPoint(x: 0.27, y: 0.86)]
            case "windmill": return [CGPoint(x: 0.40, y: 0.78), CGPoint(x: 0.68, y: 0.78)]
            case "snail": return [CGPoint(x: 0.62, y: 0.79), CGPoint(x: 0.36, y: 0.79)]
            case "star": return [CGPoint(x: 0.25, y: 0.79), CGPoint(x: 0.62, y: 0.79)]
            case "boat": return [CGPoint(x: 0.36, y: 0.78), CGPoint(x: 0.60, y: 0.78)]
            default: return [CGPoint(x: 0.40, y: 0.78), CGPoint(x: 0.62, y: 0.78)]
            }
        }

        var support: Support {
            switch id {
            case "rainy", "mushroom": return .log
            case "basket", "lantern", "boat": return .hanging
            default: return .deck
            }
        }
    }

    /// Support pictures for trees with bare branches (Assets.xcassets/Treehouse): a new player's plain round deck, the
    /// branch arm a hanging space hangs from (drawn growing to the right; mirrored on the left of the trunk), and a
    /// little leaf cluster drawn over each join so it looks grown. `hangArm` lists, as fractions of that picture,
    /// where the arm starts (on the branch tip) and the point the rope hangs from.
    static let starterDeckPicture = "c2s_support_deck"
    /// How big a bought space is drawn on a bare tree, next to the plain deck's width (Shannon, 17 Nov: the spaces
    /// looked much bigger than a deck on one branch, and the big deck should be the biggest).
    static let spaceScale = 0.72
    /// Where people stand on the starter deck: on its floor, behind the front railing.
    static let starterDeckStand = [CGPoint(x: 0.40, y: 0.47), CGPoint(x: 0.62, y: 0.47)]
    static let hangArmPicture = "c2s_support_hang"
    static let joinLeavesPicture = "c2s_support_leaves"
    static let hangArm = (start: CGPoint(x: 0.087, y: 0.949), hook: CGPoint(x: 0.878, y: 0.287))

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
    /// No bed (Shannon, 16 Nov): buying one is the guide's first step, so the Shop has a purpose from the start. Its
    /// corner, back left by the railing, is left empty, and the first bed you try goes there (`starterBedSpot`).
    static let starterRoom: [(piece: String, col: Int, row: Int, wall: Bool)] = [
        ("st_lamp_ochre", 6, 6, false),      // a warm lamp, back right
        ("st_rug_woven", 2, 1, false),       // a woven rug in front
        ("coffeetable", 3, 2, false),        // a low table on it
        ("cushion", 2, 2, false),            // two floor cushions for friends
        ("cushion", 5, 2, false),
        ("st_pothos", 6, 3, false),          // a plant on a stand
        ("shelf", 3, 10, true),              // a little shelf on the trunk
        ("gift_nook", 3, 17, true),          // the gift nook, low on the trunk (Shannon, 17 Nov)
    ]

    /// Where the starter room's bed would be (the coral bed stood here until 16 Nov): a bed tried on in a bare deck goes
    /// here when it fits.
    static let starterBedSpot = GridPoint(col: 0, row: 5)

    /// Is this piece sold in the Shop's Beds aisle?
    static func isBed(_ pieceID: String) -> Bool {
        catalog.aisles.contains { $0.name == "Beds" && $0.pieces.contains(pieceID) }
    }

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
        let view = viewAliases[view] ?? view
        return catalog.rooms.first { $0.view == view }
    }

    /// Other pictures of a catalog room: the split-level terraces are the big deck (its tree spot, label and chores).
    static let viewAliases = ["terraces": "deck"]

    /// The big deck as split-level terraces (Shannon, 16 Nov): treehouses made since then. Older ones keep the plaza,
    /// because a room's grid size can't change once it's made (firestore.rules) and the terraces need 30 x 16 squares.
    static let terracesView = "terraces"

    /// Can you slide the terraces sideways to see the whole picture? Off since Shannon asked (16 Nov) that furniture is
    /// never cut off at the screen's edges: every spot is in the normal view now, so sliding would only cut sets off.
    static let terracesSlide = false

    /// The notice board painted on the trunk of the big deck (with the five letterboxes under it): tapping it opens the
    /// task board (Rumik, 18 Nov: the board in the picture is the task board, not an extra button). In the picture's
    /// own proportions, 0...1 from its top left (c2bg_deck_terraces: x 430-655, y 255-460 of 1024 x 1536).
    static let taskBoardAreas: [String: CGRect] = [
        terracesView: CGRect(x: 430.0 / 1024, y: 255.0 / 1536, width: 225.0 / 1024, height: 205.0 / 1536),
    ]

    /// Where this room's picture has the task board painted, if it does (older trees' plaza doesn't).
    static func taskBoardArea(for room: Room) -> CGRect? { taskBoardAreas[viewID(for: room)] }

    /// The stars sign (Assets: deco_stars_board, made for the big deck, 18 Nov): it stands on the top-left terrace,
    /// next to the trunk's task board, and shows this week's stars. In the picture's proportions, 0...1 from its top
    /// left (c2bg_deck_terraces: x 201-323, y 408-598 of 1024 x 1536). Tapping it opens the board's "This week".
    static let starsSignAreas: [String: CGRect] = [
        terracesView: CGRect(x: 201.0 / 1024, y: 408.0 / 1536, width: 122.0 / 1024, height: 190.0 / 1536),
    ]

    static func starsSignArea(for room: Room) -> CGRect? { starsSignAreas[viewID(for: room)] }

    /// The blank paper on the stars sign's picture, 0...1 from its top left: this week's stars are drawn there.
    static let starsSignPaper = CGRect(x: 0.152, y: 0.282, width: 0.71, height: 0.5)

    /// Is this room the terraces? Its Shop sells only the group sets, and they're sold only here.
    static func isTerraces(_ room: Room) -> Bool { viewID(for: room) == terracesView }

    /// Shop aisles only the terraces sell (and only they sell): ready-made group sets, drawn for the terraces' view.
    /// Two kinds (Shannon, 16 Nov): big ready-made group sets, which stand only in the terraces' spots, and little
    /// things (plants, bean bags, an arcade game...) for the free squares around them.
    static let groupSetsAisle = "Group sets"
    static let littleThingsAisle = "Little things"
    static let terracesAisles: Set<String> = [groupSetsAisle, littleThingsAisle]
    static let groupSetIDs: Set<String> = Set(catalog.aisles.filter { $0.name == groupSetsAisle }.flatMap(\.pieces))
    static let terracesPieceIDs: Set<String> = Set(catalog.aisles.filter { terracesAisles.contains($0.name) }.flatMap(\.pieces))

    /// Can this piece go in this room? Group sets only on the terraces; on the terraces, only group sets.
    static func fits(_ pieceID: String, in room: Room) -> Bool { terracesPieceIDs.contains(pieceID) == isTerraces(room) }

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
    /// The tree the home screen shows (the forest clearing if the catalog has it).
    static var homeTree: TreeCatalog.Tree { catalog.home ?? catalog.tree }

    /// Backgrounds a treehouse can switch to (Shannon, 19 Nov: one per house, any member changes it in House
    /// settings). Every picture is the home tree's picture with only the scenery behind it changed (same tree pixels,
    /// 1024 x 2685), so all the catalog's spots stay where they are. Each has a small `<img>_thumb` for the picker.
    struct TreeBackground: Identifiable, Equatable {
        let id: String          // stored on the house document as `treeBg`
        let img: String         // asset name of the full tree picture
        let label: String
        var thumb: String { img + "_thumb" }
    }
    static let treeBackgrounds: [TreeBackground] = [
        TreeBackground(id: "sky", img: "c2bg_tree_orig_bare", label: "Blue sky"),
        TreeBackground(id: "meadow", img: "c2bg_tree_bg_meadow", label: "Golden meadow"),
        TreeBackground(id: "blossom", img: "c2bg_tree_bg_blossom", label: "Blossom hills"),
        TreeBackground(id: "dusk", img: "c2bg_tree_bg_dusk", label: "Cozy dusk"),
        TreeBackground(id: "forest", img: "c2bg_tree_bg_forest", label: "Forest"),
        TreeBackground(id: "bright", img: "c2bg_tree_bg_bright", label: "Bright sky"),
    ]
    static let defaultTreeBackground = "sky"
    static func treeBackground(_ id: String?) -> TreeBackground {
        treeBackgrounds.first { $0.id == id } ?? treeBackgrounds.first { $0.id == defaultTreeBackground }!
    }
    /// The picture the home screen draws for a house's background choice; the catalog's own picture when the
    /// choice is the default or its picture is missing.
    static func homeTreePicture(for id: String?) -> String {
        let bg = treeBackground(id)
        guard bg.id != defaultTreeBackground, UIImage(named: bg.img) != nil else { return homeTree.img }
        return bg.img
    }
    static let emptyTreePicture = "c2bg_tree_empty"

    /// The open treehouse's background choice, for pictures drawn outside SwiftUI (rooms, the café): set from the
    /// tree screen. Rooms redraw when it changes (`treeBackgroundChanged`).
    static var currentTreeBg = defaultTreeBackground {
        didSet { if currentTreeBg != oldValue { NotificationCenter.default.post(name: treeBackgroundChanged, object: nil) } }
    }
    static let treeBackgroundChanged = Notification.Name("treeBackgroundChanged")

    /// A room's (or the café's) picture with the chosen background's sky in it (Shannon, 19 Nov: the decks' skies
    /// follow the tree's background): `<picture>_<background>` when there is one, otherwise the picture itself.
    /// Made by ios-dev-class-final/tools/room_sky.py from ChatGPT's sky for each background.
    static func roomPicture(_ name: String) -> String {
        let bg = treeBackground(currentTreeBg).id
        guard bg != defaultTreeBackground else { return name }
        let variant = name + "_" + bg
        if let known = roomPictureCache[variant] { return known ? variant : name }
        let has = UIImage(named: variant) != nil
        roomPictureCache[variant] = has
        return has ? variant : name
    }
    private static var roomPictureCache: [String: Bool] = [:]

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
    /// The big deck's starting furniture (Shannon, 16 Nov): deliberately plain, so the group wants to make it nicer
    /// with the community pieces from the Shop (the long sofa, bean bags, picnic table, campfire...). A straw mat
    /// with a crate table, a plain bench behind it, and two stools and a crate seat around it (the lantern posts came
    /// out on 16 Nov: Shannon didn't like them): all humble unpainted wood (the "pl_" pieces, drawn for this). Anyone can move, swap or put away
    /// any of it. (piece, col, row) on the 7 x 8 grid, row 0 at the front; replaces the catalog's old "deck" starters.
    /// Only new treehouses get it.
    static let bigDeckStarter: [(piece: String, col: Int, row: Int, flip: Bool)] = [
        ("pl_mat", 1, 3, false),            // 4 x 2
        ("pl_crate_table", 2, 4, false),    // on the back half of the mat
        ("pl_bench", 2, 5, false),          // 3 x 1, behind the table
        ("pl_stool", 1, 4, false), ("pl_stool", 4, 4, false),
        ("pl_crate_seat", 2, 3, false),     // in front
    ]

    static func starterItems(forView view: String) -> [[String: Any]] {
        // The terraces start empty (Shannon, 16 Nov): the group decorates them however they like.
        if view == terracesView { return [] }
        if view == "deck" {
            return bigDeckStarter.filter { ItemCatalog.item($0.piece) != nil }.map {
                ["type": $0.piece, "surface": Surface.floor.rawValue, "col": $0.col, "row": $0.row, "rotation": $0.flip ? 1 : 0]
            }
        }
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
