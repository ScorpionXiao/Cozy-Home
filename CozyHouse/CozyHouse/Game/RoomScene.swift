import SpriteKit

/// Everything the scene needs to draw one room. SwiftUI builds this from HouseStore
/// and hands it over whenever something changes.
struct RoomSnapshot: Equatable {
    var room: Room
    var items: [PlacedItem]
    var visitors: [Visitor]
    var editable: Bool
    var selectedID: String?

    struct Visitor: Equatable {
        let id: String
        let name: String
        let lookIndex: Int
        var avatar: AvatarLook? = nil       // the character they made; nil = one of the design's three
        var thinking = false        // decorating right now: stands still with the thinking expression
    }
}

/// SpriteKit view of one treehouse room: the room's finished picture with the furniture
/// placed on top, using the picture's own camera (see RoomCamera).
///
/// The design's 1024 x 1790 drawing space is scaled to fill the view's height and centred,
/// like the demo (the sides of the picture are cropped on narrow phones).
///
/// Input: tap a piece to select it, drag to move it. Floor pieces snap to squares,
/// wall pieces move along the back wall. A red outline shows where something can't go.
/// Results go out through the closures below; the scene never writes to Firebase itself.
final class RoomScene: SKScene {
    var onSelect: ((String?) -> Void)?
    var onMove: ((PlacedItem, GridPoint, Surface) -> Void)?
    /// Where to show the "Flip · Put away" bubble: the top middle of the selected piece, in the
    /// view's coordinates. nil = nothing selected, or a drag is going on.
    var onSelectionAnchor: ((CGPoint?) -> Void)?

    private let board = SKNode()
    private let backgroundLayer = SKNode()
    private let gridLayer = SKNode()
    private let wallLayer = SKNode()         // pictures, shelves, lights (always behind furniture)
    private let rugLayer = SKNode()
    private let standingLayer = SKNode()     // furniture + players, sorted by depth
    private let overlayLayer = SKNode()      // selection / drag outlines

    private var snapshot: RoomSnapshot?
    private var builtRoom: Room?
    private var camera_ = RoomCamera(view: Treehouse.catalog.views.values.first!)
    private var itemNodes: [String: (item: PlacedItem, node: SKNode)] = [:]
    private var visitors: [String: VisitorNode] = [:]
    private var highlightNode: SKNode?
    private var lastUpdate: TimeInterval = 0
    private var sinceWalkCheck: TimeInterval = 0

    private struct Drag {
        var item: PlacedItem
        var start: CGPoint                  // finger at touch-down, board coordinates
        var origin: GridPoint               // current snapped position
        var valid = true
        var moved = false
    }
    private var drag: Drag?

    override init(size: CGSize) {
        super.init(size: size)
        scaleMode = .resizeFill
        anchorPoint = CGPoint(x: 0.5, y: 0.5)
        backgroundColor = SKColor(hex: "#F5EFE3")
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
        updateSelectionHighlight()
        replanBlockedWalks()            // a narrower view crops more of the room's sides
    }

    /// The scene is shown again when you go from the tree into a room. A piece selected before that (one the
    /// Store just put in your room to try) needs its X and check placed now that there's a view to place them in.
    override func didMove(to view: SKView) {
        super.didMove(to: view)
        updateSelectionHighlight()
        replanBlockedWalks()
    }

    // MARK: - Applying data

    func apply(_ new: RoomSnapshot) {
        let old = snapshot
        snapshot = new

        if builtRoom != new.room {
            rebuildRoom(new.room)
        }
        gridLayer.isHidden = !new.editable

        // Items are drawn directly in scene coordinates, so a moved/flipped item is simply rebuilt.
        var seen = Set<String>()
        for item in new.items where item.surface == .floor || item.surface == .back {
            seen.insert(item.id)
            if drag?.item.id == item.id { continue }          // don't fight the finger
            if let existing = itemNodes[item.id], existing.item == item { continue }
            itemNodes[item.id]?.node.removeFromParent()
            itemNodes[item.id] = (item, makeNode(for: item))
        }
        for (id, entry) in itemNodes where !seen.contains(id) {
            entry.node.removeFromParent()
            itemNodes[id] = nil
        }

        if old?.selectedID != new.selectedID || old?.items != new.items {
            updateSelectionHighlight()
        }
        if old?.items != new.items { replanBlockedWalks() }
        syncVisitors(new.visitors)
    }

    private func makeNode(for item: PlacedItem) -> SKNode {
        let node = NodeFactory.itemNode(for: item, camera: camera_)
        let a = camera_.anchor(of: item)
        let layer: SKNode
        switch item.definition.layer {
        case .wall:
            layer = wallLayer
            node.zPosition = CGFloat(a.y)                    // higher things first, as in the design
        case .rug:
            layer = rugLayer
            node.zPosition = -CGFloat(a.z) * 100
        case .floor:
            layer = standingLayer
            node.zPosition = depthZ(z: a.z, x: a.x)
        }
        layer.addChild(node)
        return node
    }

    private func rebuildRoom(_ room: Room) {
        builtRoom = room
        camera_ = RoomCamera(view: Treehouse.view(for: room))
        [backgroundLayer, gridLayer, wallLayer, rugLayer, standingLayer, overlayLayer].forEach { $0.removeAllChildren() }
        itemNodes = [:]
        visitors = [:]
        highlightNode = nil
        drag = nil
        backgroundLayer.addChild(NodeFactory.backgroundNode(camera: camera_))
        gridLayer.addChild(NodeFactory.gridLines(camera: camera_, grid: Treehouse.floorGrid(for: room),
                                                 blocked: Treehouse.blockedCells(for: room)))
        fitBoard()
    }

    /// Fill the view's height with the design's drawing space and centre it (wider views fill the width).
    private func fitBoard() {
        guard size.width > 0, size.height > 0 else { return }
        let s = camera_.sceneSize
        let scale = max(size.height / s.height, size.width / s.width)
        board.setScale(scale)
        board.position = .zero
    }

    /// Further away = drawn first. Things standing at the same depth: left to right.
    private func depthZ(z: Double, x: Double) -> CGFloat {
        CGFloat(-z * 100 + x * 0.1)
    }

    // MARK: - Selection highlight

    private func updateSelectionHighlight() {
        highlightNode?.removeFromParent()
        highlightNode = nil
        guard let id = snapshot?.selectedID, let entry = itemNodes[id] else {
            onSelectionAnchor?(nil)
            return
        }
        showHighlight(for: entry.item, valid: true)
        let frame = entry.node.calculateAccumulatedFrame()          // in the board's coordinates
        let top = convert(CGPoint(x: frame.midX, y: frame.maxY), from: board)
        onSelectionAnchor?(view.map { _ in convertPoint(toView: top) })
    }

    private func showHighlight(for item: PlacedItem, valid: Bool) {
        highlightNode?.removeFromParent()
        let node = NodeFactory.footprintHighlight(for: item, camera: camera_, valid: valid)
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
        drag = Drag(item: item, start: p, origin: GridPoint(col: item.col, row: item.row))
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard var d = drag, let touch = touches.first, let snap = snapshot else { return }
        let p = touch.location(in: board)
        let def = d.item.definition
        let surface = d.item.surface
        var origin: GridPoint
        if surface == .back {
            // Along the wall: columns are 0.5 m, rows go down in wallStep steps.
            let a = camera_.wallPosition(at: d.start), b = camera_.wallPosition(at: p)
            let dc = Int(((b.x - a.x) / Treehouse.grid.g).rounded())
            let dr = Int((-(b.y - a.y) / (GameConfig.wallStep * Treehouse.furnitureScale)).rounded())
            origin = GridPoint(col: d.item.col + dc, row: d.item.row + dr)
        } else {
            // On the floor: move by however many squares the finger moved (works even when
            // you grabbed the top of a tall bookcase).
            guard let a = camera_.floorPosition(at: d.start), let b = camera_.floorPosition(at: p) else { return }
            origin = GridPoint(col: d.item.col + Int((b.col - a.col).rounded()),
                               row: d.item.row + Int((b.row - a.row).rounded()))
        }
        origin = GridLogic.clamp(origin, size: def.footprint, grid: GridLogic.grid(of: surface, in: snap.room))
        guard origin != d.origin || !d.moved else { return }
        if !d.moved { onSelectionAnchor?(nil) }
        d.moved = true
        d.origin = origin
        d.valid = GridLogic.canPlace(def, at: origin, on: surface, room: snap.room, items: snap.items, ignoring: d.item.id)
        drag = d

        // Redraw the piece at the preview spot.
        var preview = d.item
        preview.col = origin.col
        preview.row = origin.row
        itemNodes[d.item.id]?.node.removeFromParent()
        let node = makeNode(for: preview)
        node.alpha = d.valid ? 1 : 0.55
        itemNodes[d.item.id] = (d.item, node)       // keep the real data until dropped
        showHighlight(for: preview, valid: d.valid)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let d = drag else { return }
        drag = nil
        let changed = d.origin != GridPoint(col: d.item.col, row: d.item.row)
        itemNodes[d.item.id]?.node.removeFromParent()
        var placed = d.item
        if d.moved && changed && d.valid {
            placed.col = d.origin.col
            placed.row = d.origin.row
            onMove?(d.item, d.origin, d.item.surface)   // the store's update arrives right after and matches
        }
        itemNodes[d.item.id] = (placed, makeNode(for: placed))
        updateSelectionHighlight()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchesEnded(touches, with: event)
    }

    /// Front-most furniture whose picture contains the point, then wall pieces, then rugs.
    private func item(at p: CGPoint) -> PlacedItem? {
        func hit(_ layer: ItemLayer) -> PlacedItem? {
            itemNodes.values
                .filter { $0.item.definition.layer == layer }
                .sorted { $0.node.zPosition > $1.node.zPosition }
                .first { $0.node.calculateAccumulatedFrame().contains(p) }?.item
        }
        return hit(.floor) ?? hit(.wall) ?? hit(.rug)
    }

    // MARK: - Players walking around

    private func syncVisitors(_ list: [RoomSnapshot.Visitor]) {
        let ids = Set(list.map(\.id))
        for (id, node) in visitors where !ids.contains(id) {
            node.removeFromParent()
            visitors[id] = nil
        }
        // Someone changed their character (or it just arrived): draw them again at the same spot.
        var keptSpots: [String: CGPoint] = [:]
        for v in list {
            guard let node = visitors[v.id] else { continue }
            if node.avatar != v.avatar {
                keptSpots[v.id] = node.floor
                node.removeFromParent()
                visitors[v.id] = nil
            } else {
                node.thinking = v.thinking
            }
        }
        for v in list where visitors[v.id] == nil {
            let look = Treehouse.look(forMemberIndex: v.lookIndex)
            let node = VisitorNode(art: NodeFactory.characterNode(look: look, avatar: v.avatar, name: v.name, camera: camera_),
                                   look: look, avatar: v.avatar)
            node.thinking = v.thinking
            if let spot = keptSpots[v.id] {
                node.floor = spot
            } else {
                let start = randomFreeCell()
                node.floor = CGPoint(x: CGFloat(start.col) + 0.5, y: CGFloat(start.row) + 0.5)
            }
            node.target = node.floor
            node.idle = Double.random(in: 0.5...2)
            standingLayer.addChild(node)
            visitors[v.id] = node
        }
    }

    override func update(_ currentTime: TimeInterval) {
        let dt = lastUpdate == 0 ? 0 : min(currentTime - lastUpdate, 0.1)
        lastUpdate = currentTime
        // Once a second, anyone standing on (or heading for) a square they shouldn't be on walks off it. Mostly for
        // the first moment after launch, when a walk can be planned before the room knows the screen's real width.
        sinceWalkCheck += dt
        if sinceWalkCheck > 1 {
            sinceWalkCheck = 0
            replanBlockedWalks()
        }
        let k0 = camera_.k(0)
        for node in visitors.values {
            node.step(dt: CGFloat(dt)) { [unowned self] in self.randomPath(from: node.floor) }
            // Position, size and draw order all follow the player's spot on the floor.
            let x = camera_.floorX(col: Double(node.floor.x)), z = camera_.floorZ(row: Double(node.floor.y))
            node.position = camera_.point(x: x, z: z)
            node.setScale(CGFloat(camera_.k(z) / k0))
            node.zPosition = depthZ(z: z, x: x)
        }
    }

    // Players never walk through furniture: they move square to square along a path
    // that goes around it (see `randomPath`), and re-plan when furniture lands in their way.

    /// Floor squares nobody can walk on: furniture (rugs are fine), the room's blocked squares, and squares where
    /// a character would stick out past the side of the screen.
    private func walkBlocked() -> Set<GridPoint> {
        guard let room = builtRoom else { return [] }
        var blocked = GridLogic.occupied(by: snapshot?.items ?? [], surface: .floor, layer: .floor)
        blocked.formUnion(Treehouse.blockedCells(for: room))
        blocked.formUnion(offScreenCells(in: Treehouse.floorGrid(for: room)))
        return blocked
    }

    /// The room picture fills the screen's height, so on a phone its sides are cropped and the outer floor squares
    /// (most of all at the front, where the floor is widest) are partly off screen. A character standing on one of
    /// those would be cut off at the edge (Shannon, 14 Nov), so nobody walks there. Furniture still can.
    private func offScreenCells(in grid: GridSize) -> Set<GridPoint> {
        let scale = board.xScale
        guard size.width > 0, scale > 0 else { return [] }
        let halfVisible = size.width / 2 / scale            // board units either side of the middle
        var cells = Set<GridPoint>()
        for r in 0..<grid.rows {
            for c in 0..<grid.cols {
                let x = camera_.floorX(col: Double(c) + 0.5), z = camera_.floorZ(row: Double(r) + 0.5)
                let reach = CGFloat(NodeFactory.avatarHalfReach) * camera_.unitsPerMetre(atZ: z) + 6
                if abs(camera_.point(x: x, z: z).x) + reach > halfVisible {
                    cells.insert(GridPoint(col: c, row: r))
                }
            }
        }
        return cells
    }

    private func center(_ cell: GridPoint) -> CGPoint {
        CGPoint(x: CGFloat(cell.col) + 0.5, y: CGFloat(cell.row) + 0.5)
    }

    private func cell(at floor: CGPoint, in grid: GridSize) -> GridPoint {
        GridPoint(col: min(max(Int(floor.x.rounded(.down)), 0), grid.cols - 1),
                  row: min(max(Int(floor.y.rounded(.down)), 0), grid.rows - 1))
    }

    /// A random free square (where a player appears when they come in).
    private func randomFreeCell() -> GridPoint {
        guard let room = builtRoom else { return GridPoint(col: 0, row: 0) }
        let blocked = walkBlocked()
        var free: [GridPoint] = []
        let grid = Treehouse.floorGrid(for: room)
        for r in 0..<grid.rows {
            for c in 0..<grid.cols where !blocked.contains(GridPoint(col: c, row: r)) {
                free.append(GridPoint(col: c, row: r))
            }
        }
        return free.randomElement() ?? GridPoint(col: grid.cols / 2, row: 0)
    }

    /// A walk from where the player stands to a random square they can reach, as a list of
    /// square centres. Steps go left/right/forward/back between free squares only (breadth-first
    /// search), so the walk bends around furniture. Empty if they're boxed in.
    private func randomPath(from floor: CGPoint) -> [CGPoint] {
        guard let grid = builtRoom.map(Treehouse.floorGrid) else { return [] }
        let blocked = walkBlocked()
        let start = cell(at: floor, in: grid)
        var cameFrom: [GridPoint: GridPoint] = [:]
        var queue = [start]
        var head = 0
        while head < queue.count {
            let c = queue[head]
            head += 1
            for (dc, dr) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                let n = GridPoint(col: c.col + dc, row: c.row + dr)
                guard n.col >= 0, n.row >= 0, n.col < grid.cols, n.row < grid.rows,
                      n != start, cameFrom[n] == nil, !blocked.contains(n) else { continue }
                cameFrom[n] = c
                queue.append(n)
            }
        }
        guard let goal = queue.dropFirst().randomElement() else { return [] }
        var cells = [goal]
        while let previous = cameFrom[cells[0]], previous != start { cells.insert(previous, at: 0) }
        // Line up on the middle of your own square first, so turns never clip a corner.
        // (If furniture was just put on top of you, step straight out of it instead.)
        let first = blocked.contains(start) ? [] : [center(start)]
        return first + cells.map(center)
    }

    /// Furniture moved: anyone whose walk now crosses it stops and plans a new one.
    private func replanBlockedWalks() {
        guard let grid = builtRoom.map(Treehouse.floorGrid) else { return }
        let blocked = walkBlocked()
        for node in visitors.values {
            let ahead = ([node.floor, node.target] + node.path).map { cell(at: $0, in: grid) }
            if ahead.contains(where: { blocked.contains($0) }) { node.stop() }
        }
    }
}

/// Which picture of a character to show.
enum CharacterPose: String {
    case front              // standing, or walking toward you
    case back               // walking away from you, toward the back wall
    case sideLeft, sideRight
    case thinking           // decorating
}

/// A player walking around. `floor` is its position in squares (x = col, y = row; row 0 is the front).
///
/// The character turns with the way it walks: the side view when it mostly moves left or right,
/// the back view when it walks away toward the back wall, the front view when it comes toward you
/// or stands still. While its player is decorating it stops where it is and shows the thinking expression.
final class VisitorNode: SKNode {
    var floor = CGPoint.zero
    var target = CGPoint.zero           // the square centre it's walking to right now
    var path: [CGPoint] = []            // the square centres after that
    var idle: Double = 0
    /// Decorating: stop right here and show the thinking picture (set from the scene's snapshot).
    var thinking = false {
        didSet { if thinking != oldValue { show(thinking ? .thinking : .front) } }
    }
    private let walkSpeed: CGFloat = 1.4        // squares per second
    private let look: TreeCatalog.Look
    let avatar: AvatarLook?
    private let body: SKSpriteNode?
    private let bodyWidth: CGFloat
    private var pose = CharacterPose.front

    init(art: SKNode, look: TreeCatalog.Look, avatar: AvatarLook? = nil) {
        self.look = look
        self.avatar = avatar
        body = art.childNode(withName: NodeFactory.characterBodyName) as? SKSpriteNode
        bodyWidth = body?.size.width ?? 0
        super.init()
        addChild(art)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    /// Stand still and plan a new walk on the next frame (furniture got in the way).
    func stop() {
        target = floor
        path = []
        idle = 0
    }

    /// Walk square by square along the path; at its end, wait a few seconds and ask for a new one.
    func step(dt: CGFloat, pickPath: () -> [CGPoint]) {
        if thinking {
            show(.thinking)
            return
        }
        let dx = target.x - floor.x, dy = target.y - floor.y
        let dist = hypot(dx, dy)
        if dist > 0.01 {
            let move = min(dist, walkSpeed * dt)
            floor.x += dx / dist * move
            floor.y += dy / dist * move
            if abs(dx) > abs(dy) {
                show(dx > 0 ? .sideRight : .sideLeft)
            } else {
                show(dy > 0 ? .back : .front)       // rows grow toward the back wall
            }
        } else if !path.isEmpty {
            target = path.removeFirst()         // next square, no pause
        } else {
            show(.front)
            idle -= Double(dt)
            if idle <= 0 {
                path = pickPath()
                idle = Double.random(in: 2...5)
            }
        }
    }

    private func show(_ new: CharacterPose) {
        guard new != pose, let body else { return }
        let art = NodeFactory.characterArt(look: look, avatar: avatar, pose: new)
        guard let image = art.image else { return }
        pose = new
        body.texture = SKTexture(image: image)
        body.size = CGSize(width: bodyWidth, height: bodyWidth * image.size.height / max(image.size.width, 1))
        body.xScale = art.mirrored ? -1 : 1
    }
}
