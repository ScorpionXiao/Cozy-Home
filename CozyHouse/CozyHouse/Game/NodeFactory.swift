import SpriteKit
import UIKit

/// Builds every visual in a room. This is the ONLY place that decides
/// "real art or placeholder", so swapping in the artists' images never touches game logic.
///
/// Everything is drawn through StageProjection (front-facing stage with depth).
///
/// Asset names it looks for in Assets.xcassets:
///   item_<id>              item seen from the front, e.g. "item_sofa"  (see ItemCatalog.swift)
///   item_<id>_1/_2/_3      optional: the item turned 90°/180°/270° clockwise
///   room_<theme>           whole-stage background, e.g. "room_living"  (see ArtTemplates/)
///   room_<theme>_loft / _railing / _stairs   the loft floor, its railing and the stairs,
///                          each on a transparent canvas the same size as the background
///   player_avatar          optional art for other players' characters
enum NodeFactory {

    // MARK: Room

    /// Ceiling, back wall, side walls and the floor (or the background art).
    /// The loft, railing and stairs are separate nodes (below) because furniture must
    /// be able to go in front of and behind them.
    static func roomNode(room: Room, theme: RoomTheme, proj: StageProjection) -> SKNode {
        let node = SKNode()

        if let image = image(named: theme.backgroundImage) {
            node.addChild(fullStageSprite(image, proj: proj))
            return node
        }

        let wall = SKColor(hex: theme.wallColor)
        node.addChild(shape(proj.ceilingQuad, fill: wall.lighter(0.45)))
        node.addChild(shape(proj.backWall, fill: wall))
        node.addChild(shape(proj.leftWall, fill: wall.darker(0.1)))
        node.addChild(shape(proj.rightWall, fill: wall.darker(0.1)))

        // Ceiling beams, running from the front to the back.
        let beam = SKColor(hex: theme.woodColor)
        for x in stride(from: 1, to: room.grid.cols, by: 2) {
            let bx = CGFloat(x)
            node.addChild(shape(proj.quad(col: bx - 0.15, row: 0, cols: 0.3, rows: CGFloat(room.grid.rows),
                                          height: proj.roomHeight), fill: beam))
        }

        let floorA = SKColor(hex: theme.floorColor), floorB = SKColor(hex: theme.floorAltColor)
        for r in 0..<room.grid.rows {
            for c in 0..<room.grid.cols {
                let q = proj.quad(col: CGFloat(c), row: CGFloat(r), cols: 1, rows: 1)
                node.addChild(shape(q, fill: (r + c) % 2 == 0 ? floorA : floorB))
            }
        }

        // Baseboards where the floor meets the walls.
        let c = CGFloat(room.grid.cols), rr = CGFloat(room.grid.rows)
        let edge = CGMutablePath()
        edge.addLines(between: [proj.point(col: 0, row: rr), proj.point(col: 0, row: 0),
                                proj.point(col: c, row: 0), proj.point(col: c, row: rr)])
        let baseboard = SKShapeNode(path: edge)
        baseboard.strokeColor = wall.darker(0.35)
        baseboard.lineWidth = 3
        node.addChild(baseboard)
        return node
    }

    /// The loft floor and its front edge. Art: "room_<theme>_loft", same canvas as the background.
    static func loftPlatformNode(room: Room, theme: RoomTheme, proj: StageProjection) -> SKNode {
        let node = SKNode()
        if let image = image(named: theme.backgroundImage + "_loft") {
            node.addChild(fullStageSprite(image, proj: proj))
            return node
        }
        let wood = SKColor(hex: theme.woodColor)
        for c in 0..<room.grid.cols {        // planks
            let q = proj.quad(col: CGFloat(c), row: 0, cols: 1, rows: CGFloat(room.loftRows), height: proj.loftHeight)
            node.addChild(shape(q, fill: c % 2 == 0 ? wood.lighter(0.25) : wood.lighter(0.18)))
        }
        node.addChild(shape(proj.loftFront, fill: wood))
        return node
    }

    /// The railing along the loft's front edge. Art: "room_<theme>_railing".
    static func railingNode(room: Room, theme: RoomTheme, proj: StageProjection) -> SKNode {
        let node = SKNode()
        if let image = image(named: theme.backgroundImage + "_railing") {
            node.addChild(fullStageSprite(image, proj: proj))
            return node
        }
        let wood = SKColor(hex: theme.woodColor)
        let lr = CGFloat(room.loftRows), h0 = proj.loftHeight, h1 = h0 + GameConfig.stageRailingHeight
        let posts = CGMutablePath()
        let n = room.grid.cols * 2
        for i in 0...n {
            let x = CGFloat(i) * CGFloat(room.grid.cols) / CGFloat(n)
            posts.move(to: proj.point(col: x, row: lr, height: h0))
            posts.addLine(to: proj.point(col: x, row: lr, height: h1))
        }
        let postNode = SKShapeNode(path: posts)
        postNode.strokeColor = wood.darker(0.1)
        postNode.lineWidth = 4
        node.addChild(postNode)
        let c = CGFloat(room.grid.cols)
        node.addChild(shape([proj.point(col: 0, row: lr, height: h1 - 0.08), proj.point(col: c, row: lr, height: h1 - 0.08),
                             proj.point(col: c, row: lr, height: h1 + 0.08), proj.point(col: 0, row: lr, height: h1 + 0.08)],
                            fill: wood))
        return node
    }

    /// Stairs along the left wall, from the front of the floor up to the loft. Art: "room_<theme>_stairs".
    static func stairsNode(room: Room, theme: RoomTheme, proj: StageProjection) -> SKNode {
        let node = SKNode()
        if let image = image(named: theme.backgroundImage + "_stairs") {
            node.addChild(fullStageSprite(image, proj: proj))
            return node
        }
        let wood = SKColor(hex: theme.woodColor)
        let w = CGFloat(GameConfig.stairsWidth)
        let front = CGFloat(room.grid.rows), back = CGFloat(room.loftRows)
        let steps = max(Int((front - back) * 2), 1)
        let depth = (front - back) / CGFloat(steps)
        for i in 0..<steps {
            let z0 = front - CGFloat(i + 1) * depth
            let top = CGFloat(i + 1) * proj.loftHeight / CGFloat(steps)
            let t: CGFloat = 0.15
            node.addChild(shape(proj.quad(col: 0, row: z0, cols: w, rows: depth, height: top), fill: wood.lighter(0.2)))
            node.addChild(shape([proj.point(col: 0, row: z0 + depth, height: top - t), proj.point(col: w, row: z0 + depth, height: top - t),
                                 proj.point(col: w, row: z0 + depth, height: top), proj.point(col: 0, row: z0 + depth, height: top)],
                                fill: wood))
        }
        // Side board (stringer) on the room side of the steps.
        node.addChild(shape([proj.point(col: w, row: front, height: 0), proj.point(col: w, row: back, height: proj.loftHeight - 0.35),
                             proj.point(col: w, row: back, height: proj.loftHeight), proj.point(col: w, row: front, height: 0.35)],
                            fill: wood.darker(0.15)))
        return node
    }

    private static func fullStageSprite(_ image: UIImage, proj: StageProjection) -> SKSpriteNode {
        let b = proj.bounds
        let sprite = SKSpriteNode(texture: SKTexture(image: image), size: b.size)
        sprite.position = CGPoint(x: b.midX, y: b.midY)
        return sprite
    }

    /// Grid lines on the floor, the walls and (separately, see loftGridLines) the loft. Shown in Decorate mode.
    static func gridLines(proj: StageProjection) -> SKNode {
        let cols = proj.grid.cols, rows = proj.grid.rows
        let path = CGMutablePath()
        for c in 0...cols {
            path.move(to: proj.point(col: CGFloat(c), row: 0))
            path.addLine(to: proj.point(col: CGFloat(c), row: CGFloat(rows)))
        }
        for r in 0...rows {
            path.move(to: proj.point(col: 0, row: CGFloat(r)))
            path.addLine(to: proj.point(col: CGFloat(cols), row: CGFloat(r)))
        }
        // Wall grids: back wall and both side walls.
        let wallRows = proj.wallRows
        for (wall, length) in [(Surface.back, cols), (.left, rows), (.right, rows)] {
            for c in 0...length {
                path.move(to: proj.wallPoint(wall, along: CGFloat(c), up: 0))
                path.addLine(to: proj.wallPoint(wall, along: CGFloat(c), up: CGFloat(wallRows)))
            }
            for r in 0...wallRows {
                path.move(to: proj.wallPoint(wall, along: 0, up: CGFloat(r)))
                path.addLine(to: proj.wallPoint(wall, along: CGFloat(length), up: CGFloat(r)))
            }
        }
        let node = SKShapeNode(path: path)
        node.strokeColor = SKColor(white: 0, alpha: 0.15)
        node.lineWidth = 1
        return node
    }

    static func loftGridLines(proj: StageProjection) -> SKNode {
        let path = CGMutablePath()
        let cols = proj.grid.cols, rows = proj.loftRows, h = proj.loftHeight
        for c in 0...cols {
            path.move(to: proj.point(col: CGFloat(c), row: 0, height: h))
            path.addLine(to: proj.point(col: CGFloat(c), row: CGFloat(rows), height: h))
        }
        for r in 0...rows {
            path.move(to: proj.point(col: 0, row: CGFloat(r), height: h))
            path.addLine(to: proj.point(col: CGFloat(cols), row: CGFloat(r), height: h))
        }
        let node = SKShapeNode(path: path)
        node.strokeColor = SKColor(white: 0, alpha: 0.2)
        node.lineWidth = 1
        return node
    }

    // MARK: Items

    /// An item standing on the floor. Built directly in stage coordinates (position stays .zero).
    static func itemNode(for item: PlacedItem, proj: StageProjection) -> SKNode {
        if item.surface.isWall { return wallItemNode(for: item, proj: proj) }
        let def = item.definition
        let size = item.footprint
        let l = CGFloat(item.col), b = CGFloat(item.row)
        let w = CGFloat(size.cols), d = CGFloat(size.rows)
        let base = proj.baseHeight(of: item.surface)      // 0 on the floor, loft height on the loft
        let node = SKNode()

        let art = (item.rotation > 0 ? image(named: "\(def.assetName)_\(item.rotation)") : nil) ?? image(named: def.assetName)
        if let art {
            if def.layer == .rug {
                // Flat art: stretch over the floor area it covers.
                let q = proj.quad(col: l, row: b, cols: w, rows: d, height: base)
                let box = boundingBox(q)
                let sprite = SKSpriteNode(texture: SKTexture(image: art), size: box.size)
                sprite.position = CGPoint(x: box.midX, y: box.midY)
                node.addChild(sprite)
            } else {
                node.addChild(shape(proj.quad(col: l + 0.05, row: b + 0.05, cols: w - 0.1, rows: d - 0.1, height: base),
                                    fill: SKColor(white: 0, alpha: 0.15)))
                // Standing art: bottom edge on the item's front edge, width = footprint width there.
                let front = b + d
                let width = w * proj.cell * proj.scale(atRow: front)
                let sprite = SKSpriteNode(texture: SKTexture(image: art),
                                          size: CGSize(width: width, height: width * art.size.height / max(art.size.width, 1)))
                sprite.anchorPoint = CGPoint(x: 0.5, y: 0)
                sprite.position = proj.point(col: l + w / 2, row: front, height: base)
                node.addChild(sprite)
            }
            return node
        }

        node.addChild(placeholderBox(def: def, rotation: item.rotation, l: l, b: b, w: w, d: d, base: base, proj: proj))
        return node
    }

    /// A colored 3D box (front, top and the visible side) so depth reads without art.
    private static func placeholderBox(def: ItemDefinition, rotation: Int,
                                       l: CGFloat, b: CGFloat, w: CGFloat, d: CGFloat, base baseH: CGFloat,
                                       proj: StageProjection) -> SKNode {
        let node = SKNode()
        let inset: CGFloat
        switch def.placeholderShape {
        case .circle: inset = 0.15
        case .rounded: inset = 0.07
        case .box: inset = 0.03
        }
        let x0 = l + inset, x1 = l + w - inset, z0 = b + inset, z1 = b + d - inset
        let h = max(def.height, 0.03)
        let base = SKColor(hex: def.placeholderColor)
        func p(_ x: CGFloat, _ z: CGFloat, _ y: CGFloat) -> CGPoint { proj.point(col: x, row: z, height: y + baseH) }

        if def.layer != .rug {
            node.addChild(shape(proj.quad(col: x0, row: z0, cols: x1 - x0, rows: z1 - z0, height: baseH), fill: SKColor(white: 0, alpha: 0.15)))
        }
        // Side face you can see: the right side of items left of center, and vice versa.
        let center = CGFloat(proj.grid.cols) / 2
        if x1 <= center {
            node.addChild(shape([p(x1, z1, 0), p(x1, z0, 0), p(x1, z0, h), p(x1, z1, h)], fill: base.darker(0.25)))
        } else if x0 >= center {
            node.addChild(shape([p(x0, z1, 0), p(x0, z0, 0), p(x0, z0, h), p(x0, z1, h)], fill: base.darker(0.25)))
        }
        let top = proj.quad(col: x0, row: z0, cols: x1 - x0, rows: z1 - z0, height: h + baseH)
        node.addChild(shape(top, fill: base.lighter(0.18)))
        node.addChild(shape([p(x0, z1, 0), p(x1, z1, 0), p(x1, z1, h), p(x0, z1, h)], fill: base))

        // Dot on the top face, on the side the item "faces". Rotation 0 faces the viewer.
        let midX = (x0 + x1) / 2, midZ = (z0 + z1) / 2, m: CGFloat = 0.18
        let facing = [CGPoint(x: midX, y: z1 - m), CGPoint(x: x0 + m, y: midZ),
                      CGPoint(x: midX, y: z0 + m), CGPoint(x: x1 - m, y: midZ)][rotation % 4]
        let dot = SKShapeNode(circleOfRadius: proj.cell * 0.07 * proj.scale(atRow: facing.y))
        dot.fillColor = SKColor(white: 1, alpha: 0.85)
        dot.strokeColor = .clear
        dot.position = p(facing.x, facing.y, h)
        node.addChild(dot)

        // Name on the front face (on top for flat items).
        let label = SKLabelNode(text: def.name)
        label.fontName = "AvenirNext-DemiBold"
        label.fontSize = proj.cell * 0.2 * proj.scale(atRow: z1)
        label.fontColor = SKColor(white: 0.1, alpha: 0.75)
        label.verticalAlignmentMode = .center
        label.position = def.height < 0.3 ? p(midX, midZ, h) : p(midX, z1, min(h / 2, 0.5))
        node.addChild(label)
        return node
    }

    /// Something hanging on a wall: drawn flat on the wall, in perspective on the side walls.
    private static func wallItemNode(for item: PlacedItem, proj: StageProjection) -> SKNode {
        let def = item.definition
        let q = proj.wallQuad(item.surface, col: CGFloat(item.col), row: CGFloat(item.row),
                              cols: CGFloat(item.footprint.cols), rows: CGFloat(item.footprint.rows))
        let node = SKNode()

        if let art = image(named: def.assetName) {
            let box = boundingBox(q)
            let sprite = SKSpriteNode(texture: SKTexture(image: art), size: box.size)
            sprite.position = CGPoint(x: box.midX, y: box.midY)
            if item.surface != .back {
                // Bend the picture onto the side wall. Image corners: bottom-left, bottom-right, top-left, top-right.
                // On the left wall the picture's left edge is toward the front of the room.
                let corners = item.surface == .left ? [q[1], q[0], q[2], q[3]] : [q[0], q[1], q[3], q[2]]
                let dest = corners.map { SIMD2<Float>(Float(($0.x - box.minX) / box.width), Float(($0.y - box.minY) / box.height)) }
                let src: [SIMD2<Float>] = [SIMD2(0, 0), SIMD2(1, 0), SIMD2(0, 1), SIMD2(1, 1)]
                sprite.warpGeometry = SKWarpGeometryGrid(columns: 1, rows: 1, sourcePositions: src, destinationPositions: dest)
            }
            node.addChild(sprite)
            return node
        }

        // Placeholder: a framed panel.
        let base = SKColor(hex: def.placeholderColor)
        let inner = proj.wallQuad(item.surface, col: CGFloat(item.col) + 0.08, row: CGFloat(item.row) + 0.08,
                                  cols: CGFloat(item.footprint.cols) - 0.16, rows: CGFloat(item.footprint.rows) - 0.16)
        if def.placeholderShape == .circle {
            let box = boundingBox(inner)
            let disc = SKShapeNode(ellipseIn: box)
            disc.fillColor = base
            disc.strokeColor = base.darker(0.3)
            disc.lineWidth = 3
            node.addChild(disc)
        } else {
            node.addChild(shape(q, fill: base.darker(0.3)))      // frame
            node.addChild(shape(inner, fill: base))
        }
        let label = SKLabelNode(text: def.name)
        label.fontName = "AvenirNext-DemiBold"
        label.fontSize = proj.cell * 0.18 * (item.surface == .back ? proj.backScale : 0.85)
        label.fontColor = SKColor(white: 0.1, alpha: 0.75)
        label.verticalAlignmentMode = .center
        let box = boundingBox(q)
        label.position = CGPoint(x: box.midX, y: box.midY)
        node.addChild(label)
        return node
    }

    /// Outline for the selected item / drag preview, on the floor or a wall. Green = fits, red = blocked.
    static func footprintHighlight(origin: GridPoint, size: GridSize, surface: Surface,
                                   proj: StageProjection, valid: Bool) -> SKShapeNode {
        let q = surface.isWall
            ? proj.wallQuad(surface, col: CGFloat(origin.col), row: CGFloat(origin.row),
                            cols: CGFloat(size.cols), rows: CGFloat(size.rows))
            : proj.quad(col: CGFloat(origin.col), row: CGFloat(origin.row),
                        cols: CGFloat(size.cols), rows: CGFloat(size.rows), height: proj.baseHeight(of: surface) + 0.01)
        let color = valid ? SKColor(hex: "#2A9D8F") : SKColor(hex: "#E63946")
        let node = shape(q, fill: color.withAlphaComponent(0.22))
        node.strokeColor = color
        node.lineWidth = 3
        return node
    }

    // MARK: Players

    /// A standing character with a name tag. Origin = feet; the scene scales it by depth.
    static func avatarNode(name: String, colorSeed: String, cell: CGFloat) -> SKNode {
        let node = SKNode()
        let shadow = SKShapeNode(ellipseOf: CGSize(width: cell * 0.6, height: cell * 0.18))
        shadow.fillColor = SKColor(white: 0, alpha: 0.18)
        shadow.strokeColor = .clear
        node.addChild(shadow)

        let tagY: CGFloat
        if let image = image(named: "player_avatar") {
            let width = cell * 0.8
            let sprite = SKSpriteNode(texture: SKTexture(image: image),
                                      size: CGSize(width: width, height: width * image.size.height / max(image.size.width, 1)))
            sprite.anchorPoint = CGPoint(x: 0.5, y: 0)
            node.addChild(sprite)
            tagY = sprite.size.height + cell * 0.1
        } else {
            let color = avatarColor(for: colorSeed)
            let body = SKShapeNode(rect: CGRect(x: -cell * 0.24, y: 0, width: cell * 0.48, height: cell * 0.8),
                                   cornerRadius: cell * 0.22)
            body.fillColor = color
            body.strokeColor = .white
            body.lineWidth = 2
            node.addChild(body)
            let head = SKShapeNode(circleOfRadius: cell * 0.22)
            head.fillColor = SKColor(hex: "#F3D9C4")
            head.strokeColor = .white
            head.lineWidth = 2
            head.position = CGPoint(x: 0, y: cell * 0.98)
            node.addChild(head)
            tagY = cell * 1.3
        }

        let label = SKLabelNode(text: name)
        label.fontName = "AvenirNext-Bold"
        label.fontSize = cell * 0.24
        label.fontColor = .white
        label.verticalAlignmentMode = .center
        label.position = CGPoint(x: 0, y: tagY + cell * 0.14)
        let tag = SKShapeNode(rect: CGRect(x: -label.frame.width / 2 - 6, y: tagY,
                                           width: label.frame.width + 12, height: cell * 0.3), cornerRadius: 6)
        tag.fillColor = SKColor(white: 0, alpha: 0.45)
        tag.strokeColor = .clear
        node.addChild(tag)
        node.addChild(label)
        return node
    }

    static func avatarColor(for seed: String) -> SKColor {
        let palette = ["#E76F51", "#2A9D8F", "#8E7DBE", "#F4A261", "#457B9D", "#D4A5A5"]
        let index = seed.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7fffffff } % palette.count
        return SKColor(hex: palette[index])
    }

    // MARK: Helpers

    private static func shape(_ pts: [CGPoint], fill: SKColor) -> SKShapeNode {
        let node = SKShapeNode(path: StageProjection.path(pts))
        node.fillColor = fill
        node.strokeColor = fill.darker(0.15)
        node.lineWidth = 1
        return node
    }

    private static func boundingBox(_ pts: [CGPoint]) -> CGRect {
        let xs = pts.map(\.x), ys = pts.map(\.y)
        return CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
    }

    private static var imageCache: [String: UIImage?] = [:]

    /// nil if the artists haven't added this image yet.
    static func image(named name: String) -> UIImage? {
        if let cached = imageCache[name] { return cached }
        let image = UIImage(named: name)
        imageCache[name] = image
        return image
    }
}

extension SKColor {
    convenience init(hex: String) {
        let s = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        self.init(red: CGFloat((v >> 16) & 0xff) / 255,
                  green: CGFloat((v >> 8) & 0xff) / 255,
                  blue: CGFloat(v & 0xff) / 255,
                  alpha: 1)
    }

    func darker(_ amount: CGFloat) -> SKColor { mixed(with: .black, amount) }
    func lighter(_ amount: CGFloat) -> SKColor { mixed(with: .white, amount) }

    private func mixed(with other: SKColor, _ t: CGFloat) -> SKColor {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return SKColor(red: r1 + (r2 - r1) * t, green: g1 + (g2 - g1) * t, blue: b1 + (b2 - b1) * t, alpha: a1)
    }
}
