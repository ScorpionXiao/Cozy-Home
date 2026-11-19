import Foundation
import CoreGraphics

/// What can be drawn in a room. Rugs lie flat under everything and don't block squares;
/// floor pieces block their squares; wall pieces hang on the back wall.
enum ItemLayer: String, CaseIterable {
    case rug
    case floor
    case wall
}

/// One kind of furniture (a "loveseat", not one particular loveseat in a room).
/// Built from the `pieces` of the treehouse catalog, so the art team's numbers are used as-is.
///
/// The pictures only have a front view: pieces can be flipped left to right, not turned.
struct ItemDefinition: Identifiable, Equatable {
    let id: String                    // stored in Firestore, never rename once used
    let name: String
    let footprint: GridSize           // squares covered: cols across x rows deep (wall pieces: 1 x 1)
    let layer: ItemLayer
    let width: CGFloat                // width in the room, metres (the design's × furnitureScale); drawn this wide
    let assetName: String             // picture in Assets.xcassets/Treehouse
    let price: Int
    var preferredSpot: GridPoint? = nil   // where a new one goes first, if free (catalog "at")
}

enum ItemCatalog {
    /// Pieces taken out of the game (Shannon, 15 Nov: the loveseat made the room's proportions confusing; 16 Nov: she
    /// didn't like the plain lantern post on the big deck). They aren't sold or drawn, and anyone who had one gets its
    /// price back (HouseStore.refundRetired / tidyFloor).
    static let retired: Set<String> = ["sofa_green", "pl_lantern_post"]

    /// Every piece, in Store-aisle order.
    static let all: [ItemDefinition] = {
        let pieces = Treehouse.catalog.pieces.filter { !retired.contains($0.key) }
        var order: [String] = []
        for aisle in Treehouse.catalog.aisles {
            for id in aisle.pieces where !order.contains(id) && pieces[id] != nil { order.append(id) }
        }
        let listed = Set(order)
        order += pieces.keys.filter { !listed.contains($0) }.sorted()
        return order.compactMap { id in pieces[id].map { definition(id: id, $0) } } + (pieces[giftNookID] == nil ? [giftNook] : [])
    }()

    /// The gift nook (Shannon, 17 Nov): where gifts from friends wait. It hangs on the back wall like a piece of
    /// hanging furniture, and every bedroom has one (HouseStore.ensureGiftNook). It's not sold and costs nothing; its
    /// owner can move it while decorating but not put it away. Drawn as the glass-door cabinet (Shannon, 18 Nov:
    /// `cf_nook_glass_closed`; in your own room RoomScene puts your waiting gifts behind its glass), the same picture
    /// the close-up zooms out of. A little wider than the old striped nook (0.9 m) so the gifts can be made out.
    /// Defined here, not in the catalog JSON, so a new export of Shannon's design doesn't drop it.
    static let giftNookID = "gift_nook"
    static let giftNook = ItemDefinition(id: giftNookID, name: "Gift nook", footprint: GridSize(cols: 1, rows: 1),
                                         layer: .wall, width: 1.15, assetName: "cf_nook_glass_closed", price: 0,
                                         preferredSpot: GridPoint(col: 3, row: 17))

    /// Pieces that stay in their room: they can move, but never go to storage.
    static func staysInRoom(_ type: String) -> Bool { type == giftNookID }

    /// Store aisles ("Beds", "Sofas"...), each with its pieces.
    static let aisles: [(name: String, icon: String, items: [ItemDefinition])] =
        Treehouse.catalog.aisles.map { aisle in
            (aisle.name, Treehouse.catalog.pieces[aisle.icon]?.img ?? "",
             aisle.pieces.compactMap { byID[$0] })
        }

    static func item(_ id: String) -> ItemDefinition? { byID[id] }

    /// Used when a teammate's newer app version (or an older one) placed an item this version doesn't know.
    static let unknown = ItemDefinition(id: "unknown", name: "?", footprint: GridSize(cols: 1, rows: 1),
                                        layer: .floor, width: 0.5, assetName: "", price: 0)

    private static let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    private static func definition(id: String, _ p: TreeCatalog.Piece) -> ItemDefinition {
        let layer: ItemLayer = p.kind == "wall" ? .wall : (p.kind == "rug" ? .rug : .floor)
        // Drawn and placed at Treehouse.furnitureScale of the design's size (see there).
        return ItemDefinition(id: id, name: p.name, footprint: Treehouse.footprint(of: p), layer: layer,
                              width: CGFloat(p.w * Treehouse.furnitureScale), assetName: p.img, price: p.price,
                              preferredSpot: p.at.flatMap { $0.count == 2 ? GridPoint(col: $0[0], row: $0[1]) : nil })
    }
}
