import SpriteKit

/// Everything the scene needs to draw one room. SwiftUI builds this from HouseStore
/// and hands it over whenever something changes.
struct RoomSnapshot: Equatable {
    var room: Room
    var items: [PlacedItem]
    var visitors: [Visitor]
    var editable: Bool
    var selectedID: String?

    struct Visitor: Equatable { let id: String; let name: String }
}

/// SpriteKit view of one room as a front-facing stage with depth (see StageProjection).
///
/// Orientation-agnostic: the stage is built in its own coordinates and scaled to
/// fit whatever size the view has.
///
/// Input: tap an item to select it, drag to move it. Furniture snaps to floor cells,
/// wall items snap to wall cells and can be dragged from one wall to another.
/// A red outline shows where something can't go. Results go out through the closures below;
/// the scene never writes to Firebase itself.
final class RoomScene: SKScene {
    var onSelect: ((String?) -> Void)?
    var onMove: ((PlacedItem, GridPoint, Surface) -> Void)?

    private let cell = GameConfig.cellSize
    private let board = SKNode()
    private let backgroundLayer = SKNode()
    private let gridLayer = SKNode()
    private let wallLayer = SKNode()         // paintings, windows... (always behind furniture)
    private let rugLayer = SKNode()
    private let standingLayer = SKNode()     // furniture + players, sorted by depth
    private let overlayLayer = SKNode()      // selection / drag outlines

    private var snapshot: RoomSnapshot?
    private var builtRoom: Room?
    private var proj = StageProjection(grid: GridSize(cols: 1, rows: 1), cell: GameConfig.cellSize)
    private var itemNodes: [String: (item: PlacedItem, node: SKNode)] = [:]
    private var visitors: [String: VisitorNode] = [:]
    private var highlightNode: SKNode?
    private var loftGrid: SKNode?
    private var lastUpdate: TimeInterval = 0

    private struct Drag {
        var item: PlacedItem
        var startDeck: Surface                          // deck (floor/loft) under the finger at touch-down
        var startPos: (col: CGFloat, row: CGFloat)      // position on that deck at touch-down
        var grab: GridPoint                             // wall items: which of its cells the finger holds
        var origin: GridPoint                           // current snapped position
        var surface: Surface                            // current surface (wall items can change wall)
        var valid = true
        var moved = false
    }
    private var drag: Drag?

    override init(size: CGSize) {
        super.init(size: size)
        scaleMode = .resizeFill
        anchorPoint = CGPoint(x: 0.5, y: 0.5)
        backgroundColor = SKColor(hex: "#F6EFE6")
        addChild(board)
        for (z, layer) in [backgroundLayer, gridLayer, wallLayer, rugLayer, standingLayer, overlayLayer].enumerated() {
            layer.zPosition = CGFloat(z) * 10_000
            board.addChild(layer)
        }
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        fitBoard()
    }

    // MARK: - Applying data

    func apply(_ new: RoomSnapshot) {
        let old = snapshot
        snapshot = new

        if builtRoom != new.room {
            rebuildRoom(new.room)
        }
        gridLayer.isHidden = !new.editable
        loftGrid?.isHidden = !new.editable

        // Items are drawn directly in stage coordinates, so a moved/rotated item is simply rebuilt.
        var seen = Set<String>()
        for item in new.items {
            seen.insert(item.id)
            if drag?.item.id == item.id { continue }          // don't fight the finger
            if let existing = itemNodes[item.id], existing.item == item { continue }
            itemNodes[item.id]?.node.removeFromParent()
            let node = makeNode(for: item)
            itemNodes[item.id] = (item, node)
        }
        for (id, entry) in itemNodes where !seen.contains(id) {
            entry.node.removeFromParent()
            itemNodes[id] = nil
        }

        if old?.selectedID != new.selectedID || old?.items != new.items {
            updateSelectionHighlight()
        }
        syncVisitors(new.visitors)
    }

    private func makeNode(for item: PlacedItem) -> SKNode {
        let node = NodeFactory.itemNode(for: item, proj: proj)
        node.zPosition = depthZ(for: item)
        let layer: SKNode
        switch item.definition.layer {
        case .wall: layer = wallLayer
        case .rug: layer = rugLayer
        case .floor: layer = standingLayer
        }
        layer.addChild(node)
        return node
    }

    private func rebuildRoom(_ room: Room) {
        builtRoom = room
        proj = StageProjection(grid: room.grid, cell: cell, loftRows: room.loftRows, wallRows: room.wallRows)
        [backgroundLayer, gridLayer, wallLayer, rugLayer, standingLayer, overlayLayer].forEach { $0.removeAllChildren() }
        itemNodes = [:]
        visitors = [:]
        highlightNode = nil
        drag = nil
        backgroundLayer.addChild(NodeFactory.roomNode(room: room, theme: RoomThemes.theme(room.theme), proj: proj))
        gridLayer.addChild(NodeFactory.gridLines(proj: proj))

        // Loft, railing and stairs live in the depth-sorted layer with the furniture.
        loftGrid = nil
        if room.loftRows > 0 {
            let theme = RoomThemes.theme(room.theme)
            let lr = CGFloat(room.loftRows)
            let platform = NodeFactory.loftPlatformNode(room: room, theme: theme, proj: proj)
            platform.zPosition = lr * 100 + 10
            let grid = NodeFactory.loftGridLines(proj: proj)
            grid.zPosition = lr * 100 + 15
            let railing = NodeFactory.railingNode(room: room, theme: theme, proj: proj)
            railing.zPosition = lr * 100 + 40
            let stairs = NodeFactory.stairsNode(room: room, theme: theme, proj: proj)
            stairs.zPosition = CGFloat(room.grid.rows) * 100 + 5
            [platform, grid, railing, stairs].forEach(standingLayer.addChild)
            loftGrid = grid
        }
        fitBoard()
    }

    /// Scale and center the stage so it fits the view with a margin.
    private func fitBoard() {
        guard builtRoom != nil, size.width > 0, size.height > 0 else { return }
        let b = proj.bounds
        let m = GameConfig.roomMargin
        let scale = max(0.05, min((size.width - 2 * m) / b.width, (size.height - 2 * m) / b.height))
        board.setScale(scale)
        board.position = CGPoint(x: -b.midX * scale, y: -b.midY * scale)
    }

    /// Things closer to the front are drawn on top.
    /// Floor items sort by how far forward they reach. Everything on the loft sits in a band
    /// between the loft floor and its railing, so it's drawn over things under the loft.
    private func depthZ(for item: PlacedItem) -> CGFloat {
        let front = CGFloat(item.row + item.footprint.rows)
        if item.surface == .loft {
            return CGFloat(builtRoom?.loftRows ?? 0) * 100 + 20 + front + CGFloat(item.col) * 0.01
        }
        return depthZ(frontRow: front, col: CGFloat(item.col))
    }

    private func depthZ(frontRow: CGFloat, col: CGFloat) -> CGFloat {
        frontRow * 100 + col * 0.1
    }

    // MARK: - Selection highlight

    private func updateSelectionHighlight() {
        highlightNode?.removeFromParent()
        highlightNode = nil
        guard let id = snapshot?.selectedID, let entry = itemNodes[id] else { return }
        showHighlight(origin: GridPoint(col: entry.item.col, row: entry.item.row), size: entry.item.footprint,
                      surface: entry.item.surface, valid: true)
    }

    private func showHighlight(origin: GridPoint, size: GridSize, surface: Surface, valid: Bool) {
        highlightNode?.removeFromParent()
        let node = NodeFactory.footprintHighlight(origin: origin, size: size, surface: surface, proj: proj, valid: valid)
        overlayLayer.addChild(node)
        highlightNode = node
    }

    // MARK: - Touch: select & drag

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first, let snap = snapshot, snap.editable else { return }
        let p = touch.location(in: board)
        guard let item = item(at: p) else {
            onSelect?(nil)
            return
        }
        onSelect?(item.id)
        var grab = GridPoint(col: 0, row: 0)
        if let w = proj.wallPosition(at: p), w.wall == item.surface {
            grab = GridPoint(col: Int(floor(w.col)) - item.col, row: Int(floor(w.row)) - item.row)
        }
        let deck = proj.deckPosition(at: p)
        drag = Drag(item: item, startDeck: deck.deck, startPos: (deck.col, deck.row), grab: grab,
                    origin: GridPoint(col: item.col, row: item.row), surface: item.surface)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard var d = drag, let touch = touches.first, let snap = snapshot else { return }
        let p = touch.location(in: board)
        let size = d.item.footprint
        let origin: GridPoint
        var surface = d.surface
        if d.item.surface.isWall {
            // Wall items follow the wall cell under the finger, on whichever wall that is.
            guard let w = proj.wallPosition(at: p) else { return }
            surface = w.wall
            origin = GridLogic.clamp(GridPoint(col: Int(floor(w.col)) - d.grab.col, row: Int(floor(w.row)) - d.grab.row),
                                     size: size, grid: GridLogic.grid(of: surface, in: snap.room))
        } else {
            let now = proj.deckPosition(at: p)
            if now.deck == d.startDeck {
                // Same deck as where the finger started: move by however many cells the finger
                // moved (works even when you grabbed the top of a tall bookshelf).
                surface = d.item.surface
                let dc = Int((now.col - d.startPos.col).rounded())
                let dr = Int((now.row - d.startPos.row).rounded())
                origin = GridLogic.clamp(GridPoint(col: d.item.col + dc, row: d.item.row + dr),
                                         size: size, grid: GridLogic.grid(of: surface, in: snap.room))
            } else {
                // Finger moved onto the other deck: put the item under the finger there.
                surface = now.deck
                origin = GridLogic.clamp(GridPoint(col: Int(floor(now.col)) - size.cols / 2, row: Int(floor(now.row)) - size.rows + 1),
                                         size: size, grid: GridLogic.grid(of: surface, in: snap.room))
            }
        }
        guard origin != d.origin || surface != d.surface || !d.moved else { return }
        d.moved = true
        d.origin = origin
        d.surface = surface
        d.valid = GridLogic.canPlace(d.item.definition, rotation: d.item.rotation, at: origin, on: surface,
                                     room: snap.room, items: snap.items, ignoring: d.item.id)
        drag = d

        // Redraw the item at the preview spot.
        var preview = d.item
        preview.col = origin.col
        preview.row = origin.row
        preview.surface = surface
        itemNodes[d.item.id]?.node.removeFromParent()
        let node = makeNode(for: preview)
        node.alpha = d.valid ? 1 : 0.55
        itemNodes[d.item.id] = (d.item, node)       // keep the real data until dropped
        showHighlight(origin: origin, size: size, surface: surface, valid: d.valid)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let d = drag else { return }
        drag = nil
        let changed = d.origin != GridPoint(col: d.item.col, row: d.item.row) || d.surface != d.item.surface
        itemNodes[d.item.id]?.node.removeFromParent()
        var placed = d.item
        if d.moved && changed && d.valid {
            placed.col = d.origin.col
            placed.row = d.origin.row
            placed.surface = d.surface
            onMove?(d.item, d.origin, d.surface)   // the store's update arrives right after and matches
        }
        itemNodes[d.item.id] = (placed, makeNode(for: placed))
        updateSelectionHighlight()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchesEnded(touches, with: event)
    }

    /// Front-most furniture whose drawing contains the point, then wall items, then whatever covers the floor cell there.
    private func item(at p: CGPoint) -> PlacedItem? {
        let standing = itemNodes.values
            .filter { $0.item.definition.layer == .floor }
            .sorted { $0.node.zPosition > $1.node.zPosition }
        if let hit = standing.first(where: { $0.node.calculateAccumulatedFrame().contains(p) }) {
            return hit.item
        }
        if let w = proj.wallPosition(at: p) {
            let cellPoint = GridPoint(col: Int(floor(w.col)), row: Int(floor(w.row)))
            return itemNodes.values.map(\.item).first { item in
                item.surface == w.wall
                    && cellPoint.col >= item.col && cellPoint.col < item.col + item.footprint.cols
                    && cellPoint.row >= item.row && cellPoint.row < item.row + item.footprint.rows
            }
        }
        let deck = proj.deckPosition(at: p)
        guard deck.deck == .loft || proj.floorQuadContains(p) else { return nil }
        let cellPoint = GridPoint(col: Int(floor(deck.col)), row: Int(floor(deck.row)))
        let candidates = itemNodes.values.map(\.item).filter { item in
            item.surface == deck.deck
                && cellPoint.col >= item.col && cellPoint.col < item.col + item.footprint.cols
                && cellPoint.row >= item.row && cellPoint.row < item.row + item.footprint.rows
        }
        return candidates.first { $0.definition.layer == .floor } ?? candidates.first
    }

    // MARK: - Other players as wandering NPCs

    private func syncVisitors(_ list: [RoomSnapshot.Visitor]) {
        let ids = Set(list.map(\.id))
        for (id, node) in visitors where !ids.contains(id) {
            node.removeFromParent()
            visitors[id] = nil
        }
        for v in list where visitors[v.id] == nil {
            let node = VisitorNode(art: NodeFactory.avatarNode(name: v.name, colorSeed: v.id, cell: cell))
            let start = randomFreeCell()
            node.floor = CGPoint(x: CGFloat(start.col) + 0.5, y: CGFloat(start.row) + 0.5)
            node.target = node.floor
            node.idle = Double.random(in: 0.5...2)
            standingLayer.addChild(node)
            visitors[v.id] = node
        }
    }

    override func update(_ currentTime: TimeInterval) {
        let dt = lastUpdate == 0 ? 0 : min(currentTime - lastUpdate, 0.1)
        lastUpdate = currentTime
        for node in visitors.values {
            node.step(dt: CGFloat(dt)) { [unowned self] in
                let c = self.randomFreeCell()
                return CGPoint(x: CGFloat(c.col) + 0.5, y: CGFloat(c.row) + 0.5)
            }
            // Position, size and draw order all follow the visitor's spot on the floor.
            node.position = proj.point(col: node.floor.x, row: node.floor.y)
            node.setScale(proj.scale(atRow: node.floor.y))
            node.zPosition = depthZ(frontRow: node.floor.y + 0.3, col: node.floor.x)
        }
    }

    /// A random cell not covered by furniture (rugs are fine to stand on).
    private func randomFreeCell() -> GridPoint {
        guard let grid = builtRoom?.grid else { return GridPoint(col: 0, row: 0) }
        var blocked = GridLogic.occupied(by: snapshot?.items ?? [], surface: .floor, layer: .floor)
        if let room = builtRoom { blocked.formUnion(GridLogic.stairsCells(in: room)) }
        var free: [GridPoint] = []
        for r in 0..<grid.rows {
            for c in 0..<grid.cols where !blocked.contains(GridPoint(col: c, row: r)) {
                free.append(GridPoint(col: c, row: r))
            }
        }
        return free.randomElement() ?? GridPoint(col: grid.cols / 2, row: grid.rows / 2)
    }
}

/// Another player walking around. `floor` is its position on the grid (x = col, y = row).
final class VisitorNode: SKNode {
    var floor = CGPoint.zero
    var target = CGPoint.zero
    var idle: Double = 0
    private let walkSpeed: CGFloat = 1.4        // cells per second

    init(art: SKNode) {
        super.init()
        addChild(art)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    /// Walk toward the target; when there, wait a few seconds and pick a new one.
    func step(dt: CGFloat, pickTarget: () -> CGPoint) {
        let dx = target.x - floor.x, dy = target.y - floor.y
        let dist = hypot(dx, dy)
        if dist > 0.01 {
            let move = min(dist, walkSpeed * dt)
            floor.x += dx / dist * move
            floor.y += dy / dist * move
        } else {
            idle -= Double(dt)
            if idle <= 0 {
                target = pickTarget()
                idle = Double.random(in: 2...5)
            }
        }
    }
}
