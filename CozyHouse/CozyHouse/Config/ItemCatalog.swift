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
    let width: CGFloat                // real width in metres; the picture is drawn this wide
    let assetName: String             // picture in Assets.xcassets/Treehouse
    let price: Int
}

enum ItemCatalog {
    /// Every piece, in Store-aisle order.
    static let all: [ItemDefinition] = {
        let pieces = Treehouse.catalog.pieces
        var order: [String] = []
        for aisle in Treehouse.catalog.aisles {
            for id in aisle.pieces where !order.contains(id) && pieces[id] != nil { order.append(id) }
        }
        let listed = Set(order)
        order += pieces.keys.filter { !listed.contains($0) }.sorted()
        return order.compactMap { id in pieces[id].map { definition(id: id, $0) } }
    }()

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
        let size = layer == .wall ? GridSize(cols: 1, rows: 1) : GridSize(cols: max(p.cols, 1), rows: max(p.rows, 1))
        return ItemDefinition(id: id, name: p.name, footprint: size, layer: layer,
                              width: CGFloat(p.w), assetName: p.img, price: p.price)
    }
}
