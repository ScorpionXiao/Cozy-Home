import SpriteKit
import CoreImage

/// Everything the scene needs to draw one room. SwiftUI builds this from HouseStore
/// and hands it over whenever something changes.
struct RoomSnapshot: Equatable {
    var room: Room
    var items: [PlacedItem]
    var visitors: [Visitor]
    var editable: Bool
    var selectedID: String?
    /// What's waiting in this room's gift nook, shown behind its glass doors (your own room only; Shannon, 18 Nov).
    var nookGifts: [CafeGiftItem] = []
    /// Chores waiting in this room, drawn as small animated props on the floor (tap one to play it).
    var chores: [ChoreProp] = []
    /// The chore Activities brought you here for: a hand points at it.
    var pointedChore: String? = nil

    struct ChoreProp: Equatable {
        let id: String              // the chore ("mop", "plant_<friend>")
        let game: String            // its mini-game: the prop's picture is chore_<game>
    }
    /// The scrapbook's things in this room: the pile and the noticeboard's tag, a gift nook, hung drawings.
    var extras = RoomExtras()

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
    /// Tapped an empty spot (the terraces) with nothing selected that fits there: its index in the catalog's spots.
    var onEmptySpot: ((Int) -> Void)?
    /// Outside Decorate: tapped the gift nook (its close-up opens; Shannon, 17 Nov).
    var onTapNook: ((PlacedItem) -> Void)?
    /// Where the gift nook's picture is, in the view's coordinates (nil: no nook in this room). For its count badge
    /// and the zoom into its close-up.
    var onNookFrame: ((CGRect?) -> Void)?
    private var nookTap: (item: PlacedItem, start: CGPoint)?
    private var lastNookFrame: CGRect?
    /// Tapped the notice board painted on the big deck's trunk (Treehouse.taskBoardAreas): the task board.
    var onTaskBoard: (() -> Void)?
    /// Tapped the stars sign standing on the big deck (Treehouse.starsSignAreas): this week's stars.
    var onStarsSign: (() -> Void)?
    /// Tapped a chore's prop in the room.
    var onChore: ((String) -> Void)?
    /// Chores that found a place on the floor (the rest are listed as cards by HouseView).
    var onChoresPlaced: ((Set<String>) -> Void)?
    /// A small orange-red dot on the painted board: something to collect on the task board.
    var taskBoardDot = false {
        didSet { if taskBoardDot != oldValue { refreshDeckDecor() } }
    }
    /// A hand that taps at the board until the player has opened the task board once.
    var taskBoardHint = false {
        didSet { if taskBoardHint != oldValue { refreshDeckDecor() } }
    }
    /// The same for the stars sign, until the stars board has been opened once.
    var starsBoardHint = false {
        didSet { if starsBoardHint != oldValue { refreshDeckDecor() } }
    }
    /// What the stars sign shows (this week's stars, avatar and name), drawn by HouseView.
    var starsSignImage: UIImage? {
        didSet { refreshStarsContent() }
    }
    /// A scrapbook prop was tapped (not while decorating): "scrapbook", "board", "nook" or "hung:<id>".
    var onProp: ((String) -> Void)?

    private let board = SKNode()
    private let backgroundLayer = SKNode()
    private let gridLayer = SKNode()
    private let wallLayer = SKNode()         // pictures, shelves, lights (always behind furniture)
    private let rugLayer = SKNode()
    private let standingLayer = SKNode()     // furniture + players, sorted by depth
    private let overlayLayer = SKNode()      // selection / drag outlines
    private let spotsNode = SKNode()         // the terraces' empty spots (in the grid layer: shown while decorating)
    private var tappedSpot: Int?             // a touch that began on an empty spot
    private enum TapTarget: Equatable { case taskBoard, starsSign, chore(String) }
    private var tappedTarget: TapTarget?     // a touch that began on the board, the sign or a chore's prop
    private let deckDecor = SKNode()         // the board's glow, its name, the dot and the hand (background layer)
    private var starsContent: SKSpriteNode?
    private var starsSignNode: SKNode?
    private var choreNodes: [String: SKNode] = [:]
    private var placedChores: [RoomSnapshot.ChoreProp] = []
    private var tapStart: CGPoint = .zero    // where that touch began (scene coordinates)

    private var snapshot: RoomSnapshot?
    private var builtRoom: Room?
    private var camera_ = RoomCamera(view: Treehouse.catalog.views.values.first!)
    private var itemNodes: [String: (item: PlacedItem, node: SKNode)] = [:]
    private var visitors: [String: VisitorNode] = [:]
    private var highlightNode: SKNode?
    private var propNodes: [(name: String?, node: SKNode)] = []   // the scrapbook's things (ScrapbookProps.swift)
    private var builtExtras: RoomExtras?
    private var propTouch: (name: String, start: CGPoint)?           // a touch that began on one of them
    private var lastUpdate: TimeInterval = 0
    private var sinceWalkCheck: TimeInterval = 0
    /// A piece just bought (Shannon, 15 Nov: show it on the piece itself). The bought copy replaces the one being tried
    /// a moment later, so it hops and sparkles when a piece of that type turns up on that square within 3 s.
    private var celebrateNext: (type: String, col: Int, row: Int, until: Date)?

    private struct Drag {
        var item: PlacedItem
        var start: CGPoint                  // finger at touch-down, board coordinates
        var origin: GridPoint               // current snapped position
        var valid = true
        var moved = false
        /// Terraces: from the finger to the middle of the piece's squares on screen, so the piece follows the finger
        /// onto whichever terrace its squares end up over.
        var toFootprint: CGVector = .zero
        /// Terraces with spots: the spots this set can stand in (it jumps to whichever is nearest the finger).
        var spotChoices: [Int] = []
    }
    private var drag: Drag?

    /// The terraces are wider than a phone (Shannon, 16 Nov: the big deck should feel huge): dragging on empty floor
    /// slides the view sideways across the whole picture. `panX` = how far right of the middle you're looking, in the
    /// picture's units; `pan` = where a sideways drag started (finger x on screen, panX then).
    private var panX: CGFloat = 0
    private var pan: (fingerX: CGFloat, startX: CGFloat)?
    private var panMoved = false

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
    ///
    /// Also (the teammate's sound branch): SpriteKit starts an audio engine of its own for every scene it shows. The
    /// game's sound all goes through `Sound`, so this one is never used: switch it off, so it doesn't interrupt the
    /// music (a short burst of noise on the phone when entering a room).
    override func didMove(to view: SKView) {
        super.didMove(to: view)
        // The treehouse's background changed: the same room with the new sky (Shannon, 19 Nov).
        if treeBgObserver == nil {
            treeBgObserver = NotificationCenter.default.addObserver(forName: Treehouse.treeBackgroundChanged, object: nil,
                                                                    queue: .main) { [weak self] _ in
                guard let self else { return }
                self.backgroundLayer.removeAllChildren()
                self.backgroundLayer.addChild(NodeFactory.backgroundNode(camera: self.camera_))
            }
        }
        if !Sound.off { audioEngine.stop() }        // (touching it starts it: not when sound is off for testing)
        updateSelectionHighlight()
        replanBlockedWalks()
        lastNookFrame = nil
        reportNook()
    }

    // MARK: - Applying data

    func apply(_ new: RoomSnapshot) {
        let old = snapshot
        snapshot = new

        let rebuilt = builtRoom != new.room
        if rebuilt {
            rebuildRoom(new.room)
        }
        let propsMoved = rebuilt || builtExtras != new.extras
        if propsMoved { layoutProps(new.extras) }
        gridLayer.isHidden = !new.editable
        if propsMoved || old?.room != new.room || old?.chores != new.chores || old?.items != new.items
            || old?.pointedChore != new.pointedChore {
            placeChores()
        }

        // Items are drawn directly in scene coordinates, so a moved/flipped item is simply rebuilt.
        var seen = Set<String>()
        for item in new.items where item.surface == .floor || item.surface == .back {
            seen.insert(item.id)
            if drag?.item.id == item.id { continue }          // don't fight the finger
            let nookChanged = item.type == ItemCatalog.giftNookID && old?.nookGifts != new.nookGifts
            if let existing = itemNodes[item.id], existing.item == item, !nookChanged { continue }
            itemNodes[item.id]?.node.removeFromParent()
            let node = makeNode(for: item)
            itemNodes[item.id] = (item, node)
            if let c = celebrateNext, c.until > Date(), item.id != HouseStore.tryOnID,
               item.definition.id == c.type, item.col == c.col, item.row == c.row {
                celebrateNext = nil
                hop(node)
            }
        }
        for (id, entry) in itemNodes where !seen.contains(id) {
            entry.node.removeFromParent()
            itemNodes[id] = nil
        }

        if old?.selectedID != new.selectedID || old?.items != new.items {
            updateSelectionHighlight()
            if drag == nil { refreshSpots() }
        }
        if old?.items != new.items { replanBlockedWalks() }
        syncVisitors(new.visitors)
        reportNook()
    }

    /// Tell SwiftUI where the gift nook is drawn (only when that changes).
    private func reportNook() {
        var frame: CGRect?
        if let view, let entry = itemNodes.values.first(where: { $0.item.type == ItemCatalog.giftNookID }) {
            let f = entry.node.calculateAccumulatedFrame()          // board coordinates
            let a = convertPoint(toView: convert(CGPoint(x: f.minX, y: f.maxY), from: board))
            let b = convertPoint(toView: convert(CGPoint(x: f.maxX, y: f.minY), from: board))
            if view.bounds.width > 0 { frame = CGRect(x: a.x, y: a.y, width: b.x - a.x, height: b.y - a.y) }
        }
        guard frame != lastNookFrame else { return }
        lastNookFrame = frame
        DispatchQueue.main.async { [weak self] in self?.onNookFrame?(frame) }
    }

    /// Draw the scrapbook's things again (the room was rebuilt, or something about them changed).
    private func layoutProps(_ extras: RoomExtras) {
        propNodes.forEach { $0.node.removeFromParent() }
        propNodes = []
        builtExtras = extras
        for prop in NodeFactory.scrapbookProps(extras, camera: camera_) {
            switch prop.layer {
            case .floor: rugLayer.addChild(prop.node)
            case .wall: wallLayer.addChild(prop.node)
            case .top: overlayLayer.addChild(prop.node)
            }
            propNodes.append((prop.name, prop.node))
        }
    }

    /// The tappable scrapbook thing under a point (board coordinates), front-most first.
    private func prop(at p: CGPoint) -> String? {
        propNodes.reversed().first { $0.name != nil && $0.node.calculateAccumulatedFrame().contains(p) }?.name
    }

    /// Call just before buying the piece being tried on: the bought one hops and sparkles when it appears.
    func celebrate(type: String, col: Int, row: Int) {
        celebrateNext = (type, col, row, Date().addingTimeInterval(3))
    }

    /// The purchase didn't go through (not enough coins).
    func cancelCelebration() { celebrateNext = nil }

    /// A little squash-and-hop (the node's origin is the piece's foot, so it springs up from the floor), and gold
    /// sparkles spraying out of its middle.
    private func hop(_ node: SKNode) {
        let up = SKAction.scaleX(by: 0.92, y: 1.12, duration: 0.11)
        up.timingMode = .easeOut
        let down = SKAction.scaleX(by: 1 / 0.92 * 1.05, y: 1 / 1.12 * 0.93, duration: 0.1)
        down.timingMode = .easeIn
        let settle = SKAction.scaleX(by: 1 / 1.05, y: 1 / 0.93, duration: 0.16)
        settle.timingMode = .easeOut
        node.run(.sequence([up, down, settle]), withKey: "bought")

        let frame = node.calculateAccumulatedFrame()
        let middle = CGPoint(x: frame.midX, y: frame.midY)
        let pt = 1 / max(board.xScale, 0.01)                // one screen point, in board units
        let reach = max(max(frame.width, frame.height) * 0.6, 56 * pt)
        for i in 0..<10 {
            let big = i % 2 == 0
            let size = (big ? 19 : 12) * pt
            let star = SKShapeNode(path: Self.sparklePath(size: size))
            star.fillColor = SKColor(red: 1, green: 0.95, blue: 0.72, alpha: 1)
            star.strokeColor = SKColor(red: 0.79, green: 0.57, blue: 0.19, alpha: 1)
            star.lineWidth = size * 0.09
            star.position = middle
            star.zPosition = 10_000
            star.setScale(0.2)
            overlayLayer.addChild(star)
            let angle = Double(i) / 10 * 2 * .pi + 0.35
            let r = reach * (big ? 1 : 0.7)
            let move = SKAction.moveBy(x: CGFloat(cos(angle)) * r, y: CGFloat(sin(angle)) * r, duration: 0.55)
            move.timingMode = .easeOut
            let grow = SKAction.scale(to: 1, duration: 0.12)
            let spin = SKAction.rotate(byAngle: 2.2, duration: 0.85)
            let fade = SKAction.sequence([.wait(forDuration: 0.4), .fadeOut(withDuration: 0.45)])
            star.run(.sequence([.group([move, grow, spin, fade]), .removeFromParent()]))
        }
    }

    /// The four-pointed sparkle of the gold coin, `size` across.
    private static func sparklePath(size: CGFloat) -> CGPath {
        let h = size / 2
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 0, y: h))
        p.addQuadCurve(to: CGPoint(x: h, y: 0), control: .zero)
        p.addQuadCurve(to: CGPoint(x: 0, y: -h), control: .zero)
        p.addQuadCurve(to: CGPoint(x: -h, y: 0), control: .zero)
        p.addQuadCurve(to: CGPoint(x: 0, y: h), control: .zero)
        return p
    }

    private func makeNode(for item: PlacedItem) -> SKNode {
        let node = NodeFactory.itemNode(for: item, camera: camera_)
        if item.type == ItemCatalog.giftNookID {
            MainActor.assumeIsolated { NookRoomArt.dress(node, gifts: snapshot?.nookGifts ?? []) }
        }
        let a = camera_.anchor(of: item)
        let layer: SKNode
        switch item.definition.layer {
        case .wall:
            layer = wallLayer
            node.zPosition = CGFloat(a.y)                    // higher things first, as in the design
        case .rug:
            layer = rugLayer
            node.zPosition = camera_.isMultiFloor ? camera_.depth(x: a.x, z: a.z) : -CGFloat(a.z) * 100
        case .floor:
            layer = standingLayer
            node.zPosition = camera_.depth(x: a.x, z: a.z)
        }
        layer.addChild(node)
        return node
    }

    private var treeBgObserver: NSObjectProtocol?

    private func rebuildRoom(_ room: Room) {
        builtRoom = room
        camera_ = RoomCamera(view: Treehouse.view(for: room))
        panX = 0
        [backgroundLayer, gridLayer, wallLayer, rugLayer, standingLayer, overlayLayer].forEach { $0.removeAllChildren() }
        itemNodes = [:]
        visitors = [:]
        highlightNode = nil
        drag = nil
        backgroundLayer.addChild(NodeFactory.backgroundNode(camera: camera_))
        gridLayer.addChild(NodeFactory.gridLines(camera: camera_, grid: Treehouse.floorGrid(for: room),
                                                 blocked: Treehouse.blockedCells(for: room)))
        gridLayer.addChild(spotsNode)
        refreshSpots()
        choreNodes = [:]
        placedChores = []
        starsSignNode = nil
        starsContent = nil
        backgroundLayer.addChild(deckDecor)
        refreshDeckDecor()
        addStarsSign()
        fitBoard()
    }

    // MARK: - The painted task board and the stars sign (big deck)

    /// An area of the room's picture (0...1 from its top left) in the board's coordinates.
    private func pictureRect(_ area: CGRect) -> CGRect {
        let f = camera_.backgroundFrame                  // the picture fills this, top left = (minX, maxY)
        return CGRect(x: f.minX + area.minX * f.width, y: f.maxY - area.maxY * f.height,
                      width: area.width * f.width, height: area.height * f.height)
    }

    /// The painted board's area (nil: this room's picture has none).
    private var taskBoardRect: CGRect? {
        builtRoom.flatMap(Treehouse.taskBoardArea(for:)).map(pictureRect)
    }

    private var starsSignRect: CGRect? {
        builtRoom.flatMap(Treehouse.starsSignArea(for:)).map(pictureRect)
    }

    /// Around the painted board (Rumik, 18 Nov: show that it's the task board and invite a tap): a soft glow that
    /// breathes along its edge, its name on a little cream tag above it, the orange-red dot when there's something to
    /// collect, and a tapping hand until the player has opened it once.
    private func refreshDeckDecor() {
        deckDecor.removeAllChildren()
        deckDecor.zPosition = 3
        if let r = taskBoardRect {
            highlight(r, title: "Task board", busy: taskBoardDot, hint: taskBoardHint)
            if taskBoardDot {
                let dot = SKShapeNode(circleOfRadius: max(r.width * 0.055, 8))
                dot.fillColor = SKColor(hex: "#E8693F")         // TH.alert: "something needs you"
                dot.strokeColor = SKColor(hex: "#FFFBF0")
                dot.lineWidth = max(r.width * 0.016, 2.5)
                dot.position = CGPoint(x: r.minX + r.width * 0.06, y: r.maxY - r.height * 0.08)   // (top right: the noticeboard's chip)
                dot.zPosition = 3
                dot.run(.repeatForever(.sequence([.scale(to: 1.18, duration: 0.6), .scale(to: 1, duration: 0.6)])))
                deckDecor.addChild(dot)
            }
        }
        // The stars sign gets the same: a glow, its name, and a hand until it's been opened once (Rumik, 18 Nov).
        if let r = starsSignRect {
            let board = CGRect(x: r.minX, y: r.minY + r.height * 0.17, width: r.width, height: r.height * 0.83)  // not the legs
            highlight(board, title: "Weekly stars", busy: false, hint: starsBoardHint)
        }
    }

    /// A soft glow that breathes along the edge of `r`, a glint that sweeps across it now and then, its name on a
    /// little cream tag above it, and (`hint`) a hand tapping at it.
    private func highlight(_ r: CGRect, title: String, busy: Bool, hint: Bool) {
        let side = min(r.width, r.height)
        let glow = SKShapeNode(rect: r.insetBy(dx: -side * 0.03, dy: -side * 0.03), cornerRadius: side * 0.08)
        glow.strokeColor = SKColor(hex: "#FFE9A6")
        glow.fillColor = .clear
        glow.lineWidth = max(side * 0.022, 3)
        glow.glowWidth = max(side * 0.05, 6)
        glow.alpha = 0.25
        let breathe = busy ? 0.55 : 0.9
        glow.run(.repeatForever(.sequence([.fadeAlpha(to: busy ? 1 : 0.85, duration: breathe),
                                           .fadeAlpha(to: 0.2, duration: breathe)])))
        deckDecor.addChild(glow)

        let glint = SKShapeNode(rectOf: CGSize(width: r.width * 0.14, height: r.height * 1.3), cornerRadius: r.width * 0.07)
        glint.fillColor = SKColor(white: 1, alpha: 0.35)
        glint.strokeColor = .clear
        glint.zRotation = -0.35
        let crop = SKCropNode()
        let maskShape = SKShapeNode(rect: r, cornerRadius: side * 0.06)
        maskShape.fillColor = .white
        crop.maskNode = maskShape
        crop.addChild(glint)
        glint.position = CGPoint(x: r.minX - r.width * 0.2, y: r.midY)
        glint.run(.repeatForever(.sequence([
            .wait(forDuration: 2.6 + Double(r.minX.truncatingRemainder(dividingBy: 7)) * 0.1),
            .moveTo(x: r.maxX + r.width * 0.2, duration: 0.9),
            .moveTo(x: r.minX - r.width * 0.2, duration: 0),
        ])))
        deckDecor.addChild(crop)

        if let tagImage = Self.tagImage(title) {
            let h = max(min(r.height * 0.2, 48), 34)
            let tag = SKSpriteNode(texture: SKTexture(image: tagImage),
                                   size: CGSize(width: h * tagImage.size.width / max(tagImage.size.height, 1), height: h))
            // over the middle of the thing, but never cut off at the side of the screen
            let room = CGFloat(GridLogic.visibleHalfWidth) - tag.size.width / 2 - 8
            tag.position = CGPoint(x: min(max(r.midX, -room), room), y: r.maxY + h * 0.62)
            tag.zPosition = 2
            tag.run(.repeatForever(.sequence([.moveBy(x: 0, y: h * 0.08, duration: 1.1),
                                              .moveBy(x: 0, y: -h * 0.08, duration: 1.1)])))
            deckDecor.addChild(tag)
        }

        if hint {
            let size = max(side * 0.32, 56)
            deckDecor.addChild(Self.tappingHand(size: size, at: CGPoint(x: r.maxX - r.width * 0.12, y: r.minY + r.height * 0.2)))
        }
    }

    /// The stars sign (an illustration standing on the deck, Assets: deco_stars_board), with this week's stars on its
    /// paper. Stands among the furniture and players, by depth.
    private func addStarsSign() {
        starsSignNode?.removeFromParent()
        starsSignNode = nil
        starsContent = nil
        guard let r = starsSignRect else { return }
        // The picture from Assets (Treehouse/deco_stars_board); if it hasn't been added, a plain drawn sign instead,
        // so the stars still show.
        let image = NodeFactory.image(named: "deco_stars_board") ?? Self.plainSignImage
        let node = SKNode()
        let sprite = SKSpriteNode(texture: SKTexture(image: image), size: r.size)
        sprite.position = CGPoint(x: r.midX, y: r.midY)
        node.addChild(sprite)
        let paper = Treehouse.starsSignPaper           // the blank paper, 0...1 of the sign picture from its top left
        let content = SKSpriteNode(color: .clear, size: CGSize(width: r.width * paper.width, height: r.height * paper.height))
        content.position = CGPoint(x: r.minX + r.width * paper.midX, y: r.maxY - r.height * paper.midY)
        content.zPosition = 1
        node.addChild(content)
        // Part of the deck: just above the picture, under furniture and players (like the painted board).
        node.zPosition = 1
        backgroundLayer.addChild(node)
        starsSignNode = node
        starsContent = content
        refreshStarsContent()
    }

    private func refreshStarsContent() {
        guard let content = starsContent else { return }
        if let image = starsSignImage {
            content.texture = SKTexture(image: image)
            content.color = .white
            content.colorBlendFactor = 0
        } else {
            content.texture = nil
            content.color = .clear
        }
    }

    // MARK: - Chores in the room (Rumik, 18 Nov: each mini-game is a little animated prop on the floor)

    /// Put each waiting chore on a free floor square, spread out, away from the board and the sign.
    private func placeChores() {
        choreNodes.values.forEach { $0.removeFromParent() }
        choreNodes = [:]
        guard let snap = snapshot, let room = builtRoom, room == snap.room, !snap.editable, !snap.chores.isEmpty else {
            if !(snapshot?.chores.isEmpty ?? true) { onChoresPlaced?([]) }
            placedChores = []
            return
        }
        let probe = ItemDefinition(id: "chore_prop", name: "", footprint: GridSize(cols: 1, rows: 1), layer: .floor,
                                   width: 0.6, assetName: "", price: 0)
        let grid = Treehouse.floorGrid(for: room)
        // away from the boards, and from the scrapbook's things on the floor (its pile of papers)
        let scrapbookThings = propNodes.filter { $0.name == "scrapbook" }.map { $0.node.calculateAccumulatedFrame() }
        let keepClear = ([taskBoardRect, starsSignRect] + scrapbookThings.map { Optional($0) })
            .compactMap { $0?.insetBy(dx: -40, dy: -40) }
        var free: [(GridPoint, CGPoint)] = []
        for r in 0..<grid.rows {
            for c in 0..<grid.cols {
                let g = GridPoint(col: c, row: r)
                guard GridLogic.canPlace(probe, at: g, on: .floor, room: room, items: snap.items) else { continue }
                let x = camera_.floorX(col: Double(c) + 0.5), z = camera_.floorZ(row: Double(r) + 0.5)
                let p = camera_.point(x: x, z: z)
                guard !keepClear.contains(where: { $0.contains(p) }) else { continue }
                free.append((g, p))
            }
        }
        // Nearer the middle of the room first (not the very front, where the buttons are).
        let midC = Double(grid.cols - 1) / 2, midR = Double(grid.rows - 1) * 0.5
        free.sort { a, b in
            let sa = abs(Double(a.0.col) - midC) * 0.5 + abs(Double(a.0.row) - midR)
            let sb = abs(Double(b.0.col) - midC) * 0.5 + abs(Double(b.0.row) - midR)
            return sa == sb ? (a.0.row, a.0.col) < (b.0.row, b.0.col) : sa < sb
        }
        var taken: [GridPoint] = []
        var placed: [RoomSnapshot.ChoreProp] = []
        for chore in snap.chores {
            let spread = free.first { f in taken.allSatisfy { max(abs($0.col - f.0.col), abs($0.row - f.0.row)) >= 3 } }
            let any = free.first { f in !taken.contains(f.0) }
            guard let spot = spread ?? any else { continue }
            taken.append(spot.0)
            free.removeAll { $0.0 == spot.0 }
            let node = choreNode(chore, at: spot.0, pointed: snap.pointedChore == chore.id)
            standingLayer.addChild(node)
            choreNodes[chore.id] = node
            placed.append(chore)
        }
        placedChores = placed
        onChoresPlaced?(Set(placed.map(\.id)))
    }

    private func choreNode(_ chore: RoomSnapshot.ChoreProp, at g: GridPoint, pointed: Bool) -> SKNode {
        let x = camera_.floorX(col: Double(g.col) + 0.5), z = camera_.floorZ(row: Double(g.row) + 0.5)
        let node = SKNode()
        node.position = camera_.point(x: x, z: z)
        node.zPosition = camera_.depth(x: x, z: z)
        let width = 0.62 * camera_.unitsPerMetre(atX: x, z: z)

        // A soft patch of gold light on the floor under it (Rumik, 18 Nov: a ring of gold so chores stand out).
        if let halo = Self.haloImage {
            let floorGlow = SKSpriteNode(texture: SKTexture(image: halo), size: CGSize(width: width * 1.9, height: width * 0.75))
            floorGlow.zPosition = -1
            floorGlow.run(.repeatForever(.sequence([.fadeAlpha(to: 0.6, duration: 1.1), .fadeAlpha(to: 1, duration: 1.1)])))
            node.addChild(floorGlow)
        }

        let body = SKNode()
        node.addChild(body)
        var height = width
        if let image = NodeFactory.image(named: "chore_" + chore.game) {
            height = width * image.size.height / max(image.size.width, 1)
            let texture = SKTexture(image: image)
            let size = CGSize(width: width, height: height)
            // A gold glow around its outline: a gold copy of the picture, blurred, behind it, breathing.
            let glow = SKEffectNode()
            glow.shouldRasterize = false
            glow.filter = CIFilter(name: "CIGaussianBlur", parameters: ["inputRadius": Double(width * 0.09)])
            let copy = SKSpriteNode(texture: texture, size: CGSize(width: size.width * 1.08, height: size.height * 1.06))
            copy.anchorPoint = CGPoint(x: 0.5, y: 0)
            copy.position = CGPoint(x: 0, y: -size.height * 0.03)
            copy.color = SKColor(hex: "#FFD25A")
            copy.colorBlendFactor = 1
            glow.addChild(copy)
            glow.zPosition = -0.5
            glow.run(.repeatForever(.sequence([.fadeAlpha(to: 0.55, duration: 1.1), .fadeAlpha(to: 1, duration: 1.1)])))
            body.addChild(glow)
            let sprite = SKSpriteNode(texture: texture, size: size)
            sprite.anchorPoint = CGPoint(x: 0.5, y: 0)
            body.addChild(sprite)
        }
        // two little sparkles that twinkle on either side
        for (i, spot) in [CGPoint(x: -width * 0.55, y: height * 0.75), CGPoint(x: width * 0.58, y: height * 0.35)].enumerated() {
            let star = SKShapeNode(path: Self.sparklePath(size: width * (i == 0 ? 0.2 : 0.15)))
            star.fillColor = SKColor(hex: "#FFF2B8")
            star.strokeColor = SKColor(hex: "#E9B949")
            star.lineWidth = width * 0.012
            star.position = spot
            star.zPosition = 2
            star.setScale(0.6)
            star.run(.repeatForever(.sequence([.wait(forDuration: Double(i) * 0.6),
                                               .group([.scale(to: 1, duration: 0.4), .fadeAlpha(to: 1, duration: 0.4)]),
                                               .group([.scale(to: 0.5, duration: 0.5), .fadeAlpha(to: 0.3, duration: 0.5)]),
                                               .wait(forDuration: 0.6)])))
            body.addChild(star)
        }
        // "!": something to do here
        let dot = SKShapeNode(circleOfRadius: width * 0.1)
        dot.fillColor = SKColor(hex: "#E8693F")
        dot.strokeColor = SKColor(hex: "#FFFBF0")
        dot.lineWidth = width * 0.035
        dot.position = CGPoint(x: width * 0.36, y: height * 0.95)
        dot.zPosition = 2
        dot.run(.repeatForever(.sequence([.scale(to: 1.2, duration: 0.5), .scale(to: 1, duration: 0.5)])))
        body.addChild(dot)

        Self.animate(body, game: chore.game, width: width, height: height)
        if pointed {
            node.addChild(Self.tappingHand(size: width * 0.55, at: CGPoint(x: width * 0.45, y: height * 0.3)))
        }
        return node
    }

    /// A plain wooden sign on two legs with a cream paper, the same proportions as deco_stars_board (used only if
    /// that picture is missing from Assets).
    private static let plainSignImage: UIImage = {
        let size = CGSize(width: 434, height: 680)
        return UIGraphicsImageRenderer(size: size).image { _ in
            let wood = UIColor(red: 0.80, green: 0.56, blue: 0.31, alpha: 1)
            let edge = UIColor(red: 0.54, green: 0.35, blue: 0.21, alpha: 1)
            for x in [70.0, 330.0] {                                     // legs
                let leg = UIBezierPath(roundedRect: CGRect(x: x, y: 540, width: 38, height: 138), cornerRadius: 8)
                wood.setFill(); leg.fill(); edge.setStroke(); leg.lineWidth = 6; leg.stroke()
            }
            let frame = UIBezierPath(roundedRect: CGRect(x: 30, y: 60, width: 374, height: 520), cornerRadius: 36)
            wood.setFill(); frame.fill(); edge.setStroke(); frame.lineWidth = 8; frame.stroke()
            let top = UIBezierPath(ovalIn: CGRect(x: 110, y: 8, width: 214, height: 110))
            wood.setFill(); top.fill(); edge.setStroke(); top.lineWidth = 7; top.stroke()
            let paper = UIBezierPath(roundedRect: CGRect(x: 66, y: 192, width: 308, height: 340), cornerRadius: 10)
            UIColor(red: 1, green: 0.97, blue: 0.89, alpha: 1).setFill(); paper.fill()
        }
    }()

    /// A round soft gold glow, fading to clear at its edge (squashed into an ellipse on the floor).
    private static let haloImage: UIImage? = {
        let side: CGFloat = 128
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { context in
            let colors = [UIColor(red: 1, green: 0.93, blue: 0.59, alpha: 0.95).cgColor,
                          UIColor(red: 1, green: 0.84, blue: 0.35, alpha: 0.5).cgColor,
                          UIColor(red: 1, green: 0.84, blue: 0.35, alpha: 0).cgColor] as CFArray
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors,
                                            locations: [0, 0.55, 1]) else { return }
            let c = CGPoint(x: side / 2, y: side / 2)
            context.cgContext.drawRadialGradient(gradient, startCenter: c, startRadius: 0, endCenter: c,
                                                 endRadius: side / 2, options: [])
        }
    }()

    /// Each prop's own little loop: the basket waits for a falling leaf, the lights blink, the dust bunnies hop...
    private static func animate(_ body: SKNode, game: String, width w: CGFloat, height h: CGFloat) {
        func loop(_ actions: [SKAction]) -> SKAction { .repeatForever(.sequence(actions)) }
        let bob = loop([.moveBy(x: 0, y: h * 0.04, duration: 0.8), .moveBy(x: 0, y: -h * 0.04, duration: 0.8)])
        bob.timingMode = .easeInEaseOut
        switch game {
        case "leaves":
            // the empty basket, and a leaf drifting down into it every few seconds
            body.run(bob)
            body.run(loop([.wait(forDuration: 1.6), .run { [weak body] in
                guard let body else { return }
                let leaf = SKShapeNode(ellipseOf: CGSize(width: w * 0.18, height: w * 0.09))
                leaf.fillColor = SKColor(hex: ["#9BB86A", "#E3A857", "#D9844F"].randomElement()!)
                leaf.strokeColor = .clear
                leaf.position = CGPoint(x: CGFloat.random(in: -w * 0.3...w * 0.3), y: h * 1.9)
                leaf.zPosition = 1
                leaf.alpha = 0
                body.addChild(leaf)
                let fall = SKAction.move(to: CGPoint(x: 0, y: h * 0.62), duration: 1.6)
                fall.timingMode = .easeIn
                leaf.run(.sequence([.group([fall, .fadeIn(withDuration: 0.3), .rotate(byAngle: 3, duration: 1.6)]),
                                    .fadeOut(withDuration: 0.25), .removeFromParent()]))
            }]))
        case "lights":
            body.run(loop([.fadeAlpha(to: 0.6, duration: 0.45), .fadeAlpha(to: 1, duration: 0.45), .wait(forDuration: 0.4)]))
        case "mop", "order", "books":
            body.run(loop([.rotate(toAngle: 0.08, duration: 0.35), .rotate(toAngle: -0.08, duration: 0.7),
                           .rotate(toAngle: 0, duration: 0.35), .wait(forDuration: 1.2)]))
        case "plant":
            let sway = loop([.rotate(toAngle: 0.05, duration: 1.2), .rotate(toAngle: -0.05, duration: 1.2)])
            sway.timingMode = .easeInEaseOut
            body.run(sway)
        case "bunnies":
            let up = SKAction.moveBy(x: 0, y: h * 0.18, duration: 0.18)
            up.timingMode = .easeOut
            let down = up.reversed()
            down.timingMode = .easeIn
            body.run(loop([up, down, .moveBy(x: 0, y: 0, duration: 0.15), up, down, .wait(forDuration: 1.6)]))
        case "dishes":
            body.run(bob)
            body.run(loop([.wait(forDuration: 0.7), .run { [weak body] in
                guard let body else { return }
                let bubble = SKShapeNode(circleOfRadius: w * CGFloat.random(in: 0.04...0.07))
                bubble.fillColor = SKColor(white: 1, alpha: 0.75)
                bubble.strokeColor = SKColor(hex: "#B7D3DE")
                bubble.lineWidth = w * 0.01
                bubble.position = CGPoint(x: CGFloat.random(in: -w * 0.25...w * 0.25), y: h * 0.75)
                bubble.zPosition = 1
                body.addChild(bubble)
                bubble.run(.sequence([.group([.moveBy(x: 0, y: h * 0.5, duration: 1.4), .fadeOut(withDuration: 1.4)]),
                                      .removeFromParent()]))
            }]))
        default:                                          // bed, laundry: a slow breath
            let breathe = loop([.scaleX(to: 1.02, y: 1.05, duration: 0.9), .scaleX(to: 1, y: 1, duration: 0.9)])
            breathe.timingMode = .easeInEaseOut
            body.run(breathe)
        }
    }

    /// A hand that taps at something: an invitation to tap.
    private static func tappingHand(size: CGFloat, at point: CGPoint) -> SKNode {
        let node = SKNode()
        node.position = point
        node.zPosition = 6
        let config = UIImage.SymbolConfiguration(pointSize: 64, weight: .bold)
        if let symbol = UIImage(systemName: "hand.point.up.left.fill", withConfiguration: config)?
            .withTintColor(UIColor(red: 0.6, green: 0.42, blue: 0.26, alpha: 1), renderingMode: .alwaysOriginal) {
            let ring = SKShapeNode(circleOfRadius: size * 0.42)
            ring.strokeColor = SKColor(hex: "#FFFBF0")
            ring.lineWidth = size * 0.06
            ring.fillColor = .clear
            ring.alpha = 0
            ring.position = CGPoint(x: -size * 0.18, y: size * 0.32)
            ring.run(.repeatForever(.sequence([
                .group([.fadeAlpha(to: 0.9, duration: 0.05), .scale(to: 0.4, duration: 0.05)]),
                .group([.fadeOut(withDuration: 0.7), .scale(to: 1.2, duration: 0.7)]),
                .wait(forDuration: 0.6),
            ])))
            node.addChild(ring)
            let hand = SKSpriteNode(texture: SKTexture(image: symbol),
                                    size: CGSize(width: size, height: size * symbol.size.height / max(symbol.size.width, 1)))
            hand.anchorPoint = CGPoint(x: 0.3, y: 0.85)
            hand.position = CGPoint(x: -size * 0.18, y: size * 0.32)
            let press = SKAction.sequence([.moveBy(x: -size * 0.06, y: size * 0.08, duration: 0.35),
                                           .moveBy(x: size * 0.06, y: -size * 0.08, duration: 0.35),
                                           .wait(forDuration: 0.65)])
            hand.run(.repeatForever(press))
            node.addChild(hand)
        }
        return node
    }

    /// A little cream tag with a honey edge and brown words in the title font (the board's name).
    private static func tagImage(_ text: String) -> UIImage? {
        var font = UIFont.systemFont(ofSize: 40, weight: .heavy)
        if let rounded = font.fontDescriptor.withDesign(.rounded) { font = UIFont(descriptor: rounded, size: 40) }
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font, .foregroundColor: UIColor(red: 0.6, green: 0.42, blue: 0.26, alpha: 1),
        ]
        let textSize = (text as NSString).size(withAttributes: attributes)
        let size = CGSize(width: ceil(textSize.width) + 56, height: ceil(textSize.height) + 26)
        return UIGraphicsImageRenderer(size: size).image { _ in
            let pill = UIBezierPath(roundedRect: CGRect(origin: .zero, size: size).insetBy(dx: 3, dy: 3),
                                    cornerRadius: (size.height - 6) / 2)
            UIColor(red: 1, green: 0.984, blue: 0.94, alpha: 1).setFill()
            pill.fill()
            UIColor(red: 0.875, green: 0.73, blue: 0.447, alpha: 1).setStroke()
            pill.lineWidth = 5
            pill.stroke()
            (text as NSString).draw(at: CGPoint(x: 28, y: 13), withAttributes: attributes)
        }
    }

    /// Draw the empty spots (terraces): glowing where the selected set fits, dim where it doesn't. A spot with a set in
    /// it shows nothing (the selected set's own spot gets the green outline instead). `ignoring`: a set being dragged,
    /// whose spot counts as empty until it's dropped.
    private func refreshSpots(ignoring ignoredID: String? = nil) {
        spotsNode.removeAllChildren()
        let spots = camera_.spots
        guard !spots.isEmpty, let snap = snapshot else { return }
        let selected = snap.selectedID.flatMap { id in snap.items.first { $0.id == id } }
        let placing = selected.flatMap { $0.surface == .floor ? $0.definition : nil }
        for spot in spots where !GridLogic.isTaken(spot, items: snap.items, ignoring: ignoredID) {
            let takes = placing.map { GridLogic.spotTakes($0, spot, room: snap.room) } ?? false
            spotsNode.addChild(NodeFactory.spotNode(spot, camera: camera_, glow: takes, dim: placing != nil && !takes))
        }
    }

    /// The empty spot under a point (board coordinates), a little generously: spots are flat on the floor.
    private func emptySpot(at p: CGPoint) -> Int? {
        guard let snap = snapshot else { return nil }
        return camera_.spots.indices.first { i in
            let spot = camera_.spots[i]
            guard !GridLogic.isTaken(spot, items: snap.items) else { return false }
            let q = camera_.quad(of: spot)
            let xs = q.map(\.x), ys = q.map(\.y)
            let box = CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
            return box.insetBy(dx: 0, dy: -24).contains(p)
        }
    }

    /// Tapped an empty spot: the selected set moves there if it fits; with nothing selected, the Shop opens for it.
    private func tapSpot(_ i: Int) {
        guard let snap = snapshot else { return }
        let spot = camera_.spots[i]
        if let id = snap.selectedID, let selected = snap.items.first(where: { $0.id == id }) {
            guard selected.surface == .floor, GridLogic.spotTakes(selected.definition, spot, room: snap.room) else {
                onSelect?(nil)
                return
            }
            onMove?(selected, spot.origin(for: selected.footprint), .floor)
            Haptics.light()
            Sound.play("deco_place")
            return
        }
        Haptics.selection()
        onEmptySpot?(i)
    }

    /// Fill the view's height with the design's drawing space and centre it (wider views fill the width).
    private func fitBoard() {
        guard size.width > 0, size.height > 0 else { return }
        let s = camera_.sceneSize
        let scale = max(size.height / s.height, size.width / s.width)
        board.setScale(scale)
        if !camera_.isMultiFloor { panX = 0 }
        panX = clampedPan(panX)
        placeBoard()
    }

    /// The picture's half width in its own units (it's drawn 1194 wide), and how far the view can slide either way.
    private func clampedPan(_ x: CGFloat) -> CGFloat {
        guard camera_.isMultiFloor, Treehouse.terracesSlide, board.xScale > 0 else { return 0 }
        let room = camera_.backgroundFrame.width / 2 - size.width / 2 / board.xScale
        return min(max(x, -max(room, 0)), max(room, 0))
    }

    private func placeBoard() {
        board.position = CGPoint(x: -panX * board.xScale, y: 0)
        if snapshot?.selectedID != nil { updateSelectionHighlight() }      // keep ✕ / ✓ over the piece
        reportNook()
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
        let node = camera_.spot(holding: item).map { NodeFactory.spotHighlight($0, camera: camera_, valid: valid) }
            ?? NodeFactory.footprintHighlight(for: item, camera: camera_, valid: valid)
        overlayLayer.addChild(node)
        highlightNode = node
    }

    // MARK: - Touch: select & drag

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        // Not decorating: the scrapbook's pile, the noticeboard, a gift nook or a hung drawing (tapped when the finger lifts).
        propTouch = nil
        if snapshot?.editable != true, let name = prop(at: touch.location(in: board)) {
            propTouch = (name, touch.location(in: self))
        }
        // On the terraces a drag that doesn't start on a piece slides the view (decorating or not).
        pan = camera_.isMultiFloor && Treehouse.terracesSlide ? (touch.location(in: self).x, panX) : nil
        panMoved = false
        tappedSpot = nil
        nookTap = nil
        tappedTarget = nil
        let p = touch.location(in: board)
        // Outside Decorate: a chore's prop, the painted task board or the stars sign takes the tap.
        if snapshot?.editable != true, let target = tapTarget(at: p) {
            tappedTarget = target
            tapStart = touch.location(in: self)
            return
        }
        // Not decorating: the gift nook can be tapped (furniture standing in front of it doesn't hide it).
        if snapshot?.editable != true, onTapNook != nil, let entry = itemNodes.values.first(where: {
            $0.item.type == ItemCatalog.giftNookID && $0.node.calculateAccumulatedFrame().contains(p)
        }) {
            nookTap = (entry.item, touch.location(in: self))
            return
        }
        guard let snap = snapshot, snap.editable else { return }
        guard let item = item(at: p) else {
            tappedSpot = emptySpot(at: p)
            tapStart = touch.location(in: self)
            // A tap on an empty spot is handled when the finger lifts; sliding terraces only let go on a tap too.
            if pan == nil && tappedSpot == nil { onSelect?(nil) }
            return
        }
        pan = nil
        onSelect?(item.id)
        Haptics.selection()
        Sound.play("ui_pop")
        Haptics.prepare()
        var d = Drag(item: item, start: p, origin: GridPoint(col: item.col, row: item.row))
        if camera_.isMultiFloor {
            let fp = item.footprint
            let mid = camera_.floorQuad(col: item.col, row: item.row, cols: fp.cols, rows: fp.rows)
            var c = CGPoint(x: mid.map(\.x).reduce(0, +) / 4, y: mid.map(\.y).reduce(0, +) / 4)
            if let spot = camera_.spot(holding: item) { c = camera_.middle(of: spot) }
            d.toFootprint = CGVector(dx: c.x - p.x, dy: c.y - p.y)
            if item.surface == .floor {
                d.spotChoices = camera_.spots.indices.filter {
                    GridLogic.spotTakes(item.definition, camera_.spots[$0], room: snap.room)
                }
            }
        }
        drag = d
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let t = propTouch, let touch = touches.first {        // the scrapbook's things: moved off, not a tap
            let p = touch.location(in: self)
            if hypot(p.x - t.start.x, p.y - t.start.y) > 12 { propTouch = nil }
        }
        if tappedSpot != nil || tappedTarget != nil, let touch = touches.first {   // moved off: not a tap after all
            let p = touch.location(in: self)
            if hypot(p.x - tapStart.x, p.y - tapStart.y) > 12 { tappedSpot = nil; tappedTarget = nil }
        }
        if let pan, let touch = touches.first {
            if abs(touch.location(in: self).x - pan.fingerX) > 6 { panMoved = true }
            let scale = max(board.xScale, 0.01)
            panX = clampedPan(pan.startX - (touch.location(in: self).x - pan.fingerX) / scale)
            placeBoard()
            return
        }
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
        } else if camera_.isMultiFloor, !d.spotChoices.isEmpty {
            // Terraces with spots: the set jumps to the spot (it fits) nearest to where the finger carried its middle.
            let mid = CGPoint(x: p.x + d.toFootprint.dx, y: p.y + d.toFootprint.dy)
            let spots = camera_.spots
            func distance(_ i: Int) -> CGFloat {
                let m = camera_.middle(of: spots[i])
                return hypot(m.x - mid.x, m.y - mid.y)
            }
            guard let nearest = d.spotChoices.min(by: { distance($0) < distance($1) }) else { return }
            origin = spots[nearest].origin(for: d.item.footprint)
        } else if camera_.isMultiFloor {
            // Terraces: the piece's squares go where the finger has carried their middle, on whichever terrace
            // that is (nothing happens over railings, steps or the trunk).
            let mid = CGPoint(x: p.x + d.toFootprint.dx, y: p.y + d.toFootprint.dy)
            guard let b = camera_.floorPosition(at: mid) else { return }
            let fp = d.item.footprint
            origin = GridPoint(col: Int((b.col - Double(fp.cols) / 2).rounded()),
                               row: Int((b.row - Double(fp.rows) / 2).rounded()))
        } else {
            // On the floor: move by however many squares the finger moved (works even when
            // you grabbed the top of a tall bookcase).
            guard let a = camera_.floorPosition(at: d.start), let b = camera_.floorPosition(at: p) else { return }
            origin = GridPoint(col: d.item.col + Int((b.col - a.col).rounded()),
                               row: d.item.row + Int((b.row - a.row).rounded()))
        }
        origin = GridLogic.clamp(origin, size: def.footprint, grid: GridLogic.grid(of: surface, in: snap.room))
        guard origin != d.origin || !d.moved else { return }
        if !d.moved {
            onSelectionAnchor?(nil)
            if !d.spotChoices.isEmpty { refreshSpots(ignoring: d.item.id) }    // its own spot is free while it moves
        }
        let firstMove = !d.moved, wasValid = d.valid
        d.moved = true
        d.origin = origin
        d.valid = GridLogic.canPlace(def, at: origin, on: surface, room: snap.room, items: snap.items, ignoring: d.item.id)
        drag = d
        // Lifted, then a tick per new square; a warning only as it turns red, not on every red square.
        if firstMove {
            Haptics.light()
            Sound.play("deco_lift")
        } else if wasValid && !d.valid {
            Haptics.warning()
            Sound.play("deco_blocked")
        } else {
            Haptics.selection()
            Sound.play("deco_tick")
        }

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
        if let target = tappedTarget {                       // a tap on the board, the sign or a chore
            tappedTarget = nil
            let tapped = !panMoved
            pan = nil
            tappedSpot = nil
            guard tapped else { return }
            Haptics.selection()
            switch target {
            case .taskBoard: onTaskBoard?()
            case .starsSign: onStarsSign?()
            case .chore(let id):
                if let node = choreNodes[id] { hop(node) }
                onChore?(id)
            }
            propTouch = nil                                  // (the scrapbook's board shares the painted board)
            return
        }
        if let tap = nookTap {                               // the gift nook (Shannon's, a piece on the wall)
            nookTap = nil
            propTouch = nil
            if let p = touches.first?.location(in: self), hypot(p.x - tap.start.x, p.y - tap.start.y) < 14 {
                onTapNook?(tap.item)
            }
            return
        }
        if let t = propTouch {
            propTouch = nil
            pan = nil
            tappedSpot = nil
            onProp?(t.name)
            return
        }
        if pan != nil || tappedSpot != nil {
            let sliding = pan != nil
            pan = nil
            if !panMoved, snapshot?.editable == true {                       // a tap on empty floor, or an empty spot
                if let i = tappedSpot { tapSpot(i) } else if sliding { onSelect?(nil) }
            }
            tappedSpot = nil
            return
        }
        guard let d = drag else { return }
        drag = nil
        let changed = d.origin != GridPoint(col: d.item.col, row: d.item.row)
        itemNodes[d.item.id]?.node.removeFromParent()
        var placed = d.item
        if d.moved && changed && d.valid {
            placed.col = d.origin.col
            placed.row = d.origin.row
            onMove?(d.item, d.origin, d.item.surface)   // the store's update arrives right after and matches
            Haptics.light()
            Sound.play("deco_place")
        } else if d.moved {
            Sound.play("deco_return")
        }
        itemNodes[d.item.id] = (placed, makeNode(for: placed))
        updateSelectionHighlight()
        reportNook()
        if !d.spotChoices.isEmpty { refreshSpots() }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        nookTap = nil
        propTouch = nil
        touchesEnded(touches, with: event)
    }

    /// What a tap outside Decorate is on: a chore's prop (front-most first), the stars sign, or the painted board.
    private func tapTarget(at p: CGPoint) -> TapTarget? {
        let chore = choreNodes
            .filter { $0.value.calculateAccumulatedFrame().insetBy(dx: -12, dy: -12).contains(p) }
            .max { $0.value.zPosition < $1.value.zPosition }
        if let chore { return .chore(chore.key) }
        if let sign = starsSignNode, sign.calculateAccumulatedFrame().contains(p) { return .starsSign }
        if taskBoardRect?.contains(p) == true { return .taskBoard }
        return nil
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
        let base = camera_.referenceUnitsPerMetre
        for node in visitors.values {
            node.step(dt: CGFloat(dt)) { [unowned self] in self.randomPath(from: node.floor) }
            // Position, size and draw order all follow the player's spot on the floor.
            let x = camera_.floorX(col: Double(node.floor.x)), z = camera_.floorZ(row: Double(node.floor.y))
            node.position = camera_.point(x: x, z: z)
            node.setScale(camera_.unitsPerMetre(atX: x, z: z) / base)
            node.zPosition = camera_.depth(x: x, z: z)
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
        // Board units either side of the middle. On the terraces too (where the view slides), people stay in the strip
        // the phone shows before sliding, so nobody is ever cut off at the edge of the first view.
        let halfVisible = size.width / 2 / scale
        var cells = Set<GridPoint>()
        for r in 0..<grid.rows {
            for c in 0..<grid.cols {
                let x = camera_.floorX(col: Double(c) + 0.5), z = camera_.floorZ(row: Double(r) + 0.5)
                let reach = CGFloat(NodeFactory.avatarHalfReach) * camera_.unitsPerMetre(atX: x, z: z) + 6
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
                      n != start, cameFrom[n] == nil, !blocked.contains(n), camera_.sameFloor(c, n) else { continue }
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
