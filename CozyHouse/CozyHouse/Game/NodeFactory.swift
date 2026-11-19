import SpriteKit
import UIKit

/// Builds every visual in a room from the treehouse pictures (Assets.xcassets/Treehouse).
/// This is the ONLY place that decides "real art or placeholder", so new art never touches game logic.
///
/// Sizes follow the design: a piece's picture is drawn `width` metres wide at its depth
/// (height from the picture's own proportions), rugs are squashed to 70 % height.
enum NodeFactory {

    // MARK: Room

    /// The room's finished picture, placed with the design's frame.
    static func backgroundNode(camera: RoomCamera) -> SKNode {
        let frame = camera.backgroundFrame
        guard let image = image(named: Treehouse.roomPicture(camera.view.img)) ?? image(named: camera.view.img) else {
            let node = SKShapeNode(rect: frame)
            node.fillColor = SKColor(hex: "#E9D8BE")
            node.strokeColor = .clear
            return node
        }
        let sprite = SKSpriteNode(texture: SKTexture(image: image), size: frame.size)
        sprite.position = CGPoint(x: frame.midX, y: frame.midY)
        return sprite
    }

    /// Floor squares, shown while decorating. Blocked squares (the café counter) are tinted.
    static func gridLines(camera: RoomCamera, grid: GridSize, blocked: Set<GridPoint>) -> SKNode {
        let node = SKNode()
        if camera.isMultiFloor {
            // Terraces: an outline round each real square, each on its own terrace (most of the grid isn't floor).
            // With spots, only the squares outside them: those are for little things; the scene draws the spots.
            let spots = camera.spots
            let path = CGMutablePath()
            for r in 0..<grid.rows {
                for c in 0..<grid.cols where !blocked.contains(GridPoint(col: c, row: r))
                    && !spots.contains(where: { $0.contains(GridPoint(col: c, row: r)) }) {
                    let q = camera.floorQuad(col: c, row: r, cols: 1, rows: 1)
                    path.addLines(between: q + [q[0]])
                }
            }
            let lines = SKShapeNode(path: path)
            lines.strokeColor = SKColor(white: 1, alpha: 0.6)
            lines.lineWidth = 1.5
            node.addChild(lines)
            return node
        }
        for cell in blocked where cell.col < grid.cols && cell.row < grid.rows {
            let quad = shape(camera.floorQuad(col: cell.col, row: cell.row, cols: 1, rows: 1),
                             fill: SKColor(white: 0, alpha: 0.12))
            quad.strokeColor = .clear
            node.addChild(quad)
        }
        let path = CGMutablePath()
        for c in 0...grid.cols {
            path.move(to: camera.floorQuad(col: c, row: 0, cols: 0, rows: grid.rows)[0])
            path.addLine(to: camera.floorQuad(col: c, row: 0, cols: 0, rows: grid.rows)[3])
        }
        for r in 0...grid.rows {
            path.move(to: camera.floorQuad(col: 0, row: r, cols: grid.cols, rows: 0)[0])
            path.addLine(to: camera.floorQuad(col: 0, row: r, cols: grid.cols, rows: 0)[1])
        }
        let lines = SKShapeNode(path: path)
        lines.strokeColor = SKColor(white: 1, alpha: 0.75)
        lines.lineWidth = 2.5
        node.addChild(lines)
        return node
    }

    // MARK: Pieces

    /// A piece at its spot in the room, already sized for its depth.
    static func itemNode(for item: PlacedItem, camera: RoomCamera) -> SKNode {
        let def = item.definition
        let a = camera.anchor(of: item)
        let node = SKNode()

        guard let image = image(named: def.assetName) else {
            // Unknown piece (from another app version): a grey box on its squares.
            let quad = shape(camera.floorQuad(col: item.col, row: item.row, cols: item.footprint.cols,
                                              rows: item.footprint.rows), fill: SKColor(white: 0.6, alpha: 0.8))
            node.addChild(quad)
            return node
        }

        let aspect = image.size.height / max(image.size.width, 1)
        let width = def.width * camera.unitsPerMetre(atX: a.x, z: a.z)
        var height = width * aspect
        if def.layer == .rug { height *= 0.7 }

        var y = a.y
        if def.layer == .wall {
            // Keep hanging things on the wall: between 0.35 m and 5.6 m (as in the design).
            let halfH = Double(def.width * aspect) / 2
            y = min(max(y, 0.35 + halfH), max(0.35 + halfH, 5.6 - halfH))
        }
        let sprite = SKSpriteNode(texture: SKTexture(image: image), size: CGSize(width: width, height: height))
        sprite.anchorPoint = def.layer == .floor ? CGPoint(x: 0.5, y: 0) : CGPoint(x: 0.5, y: 0.5)
        if item.isFlipped { sprite.xScale = -1 }
        node.addChild(sprite)
        node.position = camera.point(x: a.x, y: y, z: a.z)
        return node
    }

    /// A spot for a group set (the terraces): a soft cream outline with a + while it's empty. `glow`: the set you're
    /// placing fits here (brighter, glowing). `dim`: you're placing a set that doesn't fit here.
    static func spotNode(_ spot: TreeCatalog.View.Spot, camera: RoomCamera, glow: Bool, dim: Bool) -> SKNode {
        let node = SKNode()
        let q = camera.quad(of: spot)
        let cream = SKColor(red: 1, green: 0.97, blue: 0.86, alpha: 1)
        let outline = shape(q, fill: SKColor(white: 1, alpha: glow ? 0.3 : dim ? 0.05 : 0.16))
        outline.strokeColor = cream.withAlphaComponent(glow ? 1 : dim ? 0.3 : 0.8)
        outline.lineWidth = glow ? 5 : 3.5
        outline.lineJoin = .round
        if glow { outline.glowWidth = 5 }
        node.addChild(outline)
        let m = camera.middle(of: spot)
        let arm = min(max(abs(q[1].x - q[0].x) * 0.07, 12), 26)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: m.x - arm, y: m.y))
        path.addLine(to: CGPoint(x: m.x + arm, y: m.y))
        path.move(to: CGPoint(x: m.x, y: m.y - arm * 0.6))
        path.addLine(to: CGPoint(x: m.x, y: m.y + arm * 0.6))
        let plus = SKShapeNode(path: path)
        plus.strokeColor = SKColor(white: 1, alpha: glow ? 1 : dim ? 0.3 : 0.85)
        plus.lineWidth = 6
        plus.lineCap = .round
        node.addChild(plus)
        return node
    }

    /// Outline of the spot a set stands in (green = fine, red = taken).
    static func spotHighlight(_ spot: TreeCatalog.View.Spot, camera: RoomCamera, valid: Bool) -> SKNode {
        let color = valid ? SKColor(hex: "#7FD17F") : SKColor(hex: "#E5533D")
        let node = shape(camera.quad(of: spot), fill: color.withAlphaComponent(0.3))
        node.strokeColor = color
        node.lineWidth = 4
        node.lineJoin = .round
        return node
    }

    /// Outline of the squares a piece covers (green = fine, red = can't go there).
    /// Wall pieces get a dot where they hang.
    static func footprintHighlight(for item: PlacedItem, camera: RoomCamera, valid: Bool) -> SKNode {
        let color = valid ? SKColor(hex: "#7FD17F") : SKColor(hex: "#E5533D")
        if item.definition.layer == .wall {
            let a = camera.anchor(of: item)
            let dot = SKShapeNode(circleOfRadius: 14)
            dot.fillColor = color
            dot.strokeColor = .white
            dot.lineWidth = 3
            dot.position = camera.point(x: a.x, y: a.y, z: a.z)
            return dot
        }
        let node = shape(camera.floorQuad(col: item.col, row: item.row, cols: item.footprint.cols,
                                          rows: item.footprint.rows), fill: color.withAlphaComponent(0.3))
        node.strokeColor = color
        node.lineWidth = 4
        return node
    }

    // MARK: Players

    /// A standing character with a name tag, drawn at depth z = 0: the one the player made in the
    /// character creator (`avatar`), or else one of the design's three (Sunny, Cardigan, Beanie).
    /// Origin = feet; the scene rescales it as it walks (see RoomScene).
    static func characterNode(look: TreeCatalog.Look, avatar: AvatarLook? = nil, name: String, camera: RoomCamera) -> SKNode {
        let node = SKNode()
        let width = CGFloat(avatar == nil ? look.w : avatarWidth) * camera.referenceUnitsPerMetre
        let shadow = SKShapeNode(ellipseOf: CGSize(width: width * 0.7, height: width * 0.16))
        shadow.fillColor = SKColor(white: 0, alpha: 0.15)
        shadow.strokeColor = .clear
        node.addChild(shadow)

        var top = width * 1.3
        if let image = characterArt(look: look, avatar: avatar, pose: .front).image {
            let sprite = SKSpriteNode(texture: SKTexture(image: image),
                                      size: CGSize(width: width, height: width * image.size.height / max(image.size.width, 1)))
            sprite.anchorPoint = CGPoint(x: 0.5, y: 0)
            sprite.name = characterBodyName
            node.addChild(sprite)
            top = sprite.size.height
        }

        let tagBase = CGFloat(0.64) * camera.referenceUnitsPerMetre
        let label = SKLabelNode(text: name)
        label.fontName = "AvenirNext-Bold"
        label.fontSize = tagBase * 0.2
        label.fontColor = SKColor(hex: "#3B3D40")
        label.verticalAlignmentMode = .center
        let tagH = tagBase * 0.3
        label.position = CGPoint(x: 0, y: top + tagH / 2 + 6)
        let tag = SKShapeNode(rect: CGRect(x: -label.frame.width / 2 - 14, y: top + 6,
                                           width: label.frame.width + 28, height: tagH), cornerRadius: tagH / 2)
        tag.fillColor = SKColor(hex: "#FFFBF0")
        tag.strokeColor = SKColor(hex: "#DFBA72")
        tag.lineWidth = 3
        node.addChild(tag)
        node.addChild(label)
        return node
    }

    static let characterBodyName = "body"

    /// How wide a character's picture is in a room, in metres. 0.8 (Shannon, 15 Nov: "a little bit bigger"): they stand
    /// about 0.94 m tall, next to the design's furniture at its own size. (Was 0.64, about 0.75 m.)
    static let avatarWidth = 0.8
    /// About how far a character reaches either side of where it stands, in metres (the widest, Clip's bob,
    /// fills 0.89 of the picture's width).
    static let avatarHalfReach = avatarWidth * 0.45

    /// The picture for a character's pose. Names in Assets.xcassets/Treehouse, for each character
    /// (`c2_you`, `c2_lisa`, `c2_jo`):
    ///
    ///     c2_you          front view (already there)
    ///     c2_you_side     side view, FACING RIGHT (mirrored in code when walking left)
    ///     c2_you_back     back view
    ///     c2_you_think    front view with the thinking expression
    ///
    /// Draw them at the same size and with the feet at the same place as the front view.
    /// Until a picture exists, the front view is used (mirrored for walking left, so the
    /// character at least turns), so nothing breaks while the art is on its way.
    ///
    /// Characters made in the creator are put together from their layers instead (see AvatarArt):
    /// the puzzled face for thinking, no face for the back view, and the front view for both sides
    /// (mirrored when walking left) until side pictures of the layers exist.
    static func characterArt(look: TreeCatalog.Look, avatar: AvatarLook? = nil, pose: CharacterPose) -> (image: UIImage?, mirrored: Bool) {
        if let avatar, avatar.preset != nil {
            // A ready-made character has its own back and side pictures: nothing is mirrored.
            switch pose {
            case .front, .thinking: return (AvatarArt.image(avatar), false)
            case .back: return (AvatarArt.image(avatar, .back), false)
            case .sideLeft: return (AvatarArt.image(avatar, .left), false)
            case .sideRight: return (AvatarArt.image(avatar, .right), false)
            }
        }
        if let avatar {
            switch pose {
            case .front, .sideRight: return (AvatarArt.image(avatar), false)
            case .sideLeft: return (AvatarArt.image(avatar), true)
            // Walking toward the back wall: keep facing us. The layers have no back of the head
            // (taking the face off left a bald, blank face), so the character doesn't turn round.
            case .back: return (AvatarArt.image(avatar), false)
            case .thinking: return (AvatarArt.image(avatar, .thinking), false)
            }
        }
        let front = image(named: look.id)
        switch pose {
        case .front: return (front, false)
        case .back: return (image(named: look.id + "_back") ?? front, false)
        case .thinking: return (image(named: look.id + "_think") ?? front, false)
        case .sideRight: return (image(named: look.id + "_side") ?? front, false)
        case .sideLeft: return (image(named: look.id + "_side") ?? front, true)
        }
    }

    // MARK: Helpers

    private static func shape(_ pts: [CGPoint], fill: SKColor) -> SKShapeNode {
        let path = CGMutablePath()
        path.addLines(between: pts)
        path.closeSubpath()
        let node = SKShapeNode(path: path)
        node.fillColor = fill
        node.strokeColor = fill
        node.lineWidth = 1
        return node
    }

    private static var imageCache: [String: UIImage] = [:]
    private static var missingImages = Set<String>()

    /// nil if the picture isn't in the asset catalog (logged once, so a misnamed picture is easy to spot).
    static func image(named name: String) -> UIImage? {
        guard !name.isEmpty else { return nil }
        if let cached = imageCache[name] { return cached }
        if missingImages.contains(name) { return nil }
        guard let image = UIImage(named: name) else {
            missingImages.insert(name)
            print("Art: no picture named \"\(name)\" in Assets.xcassets (rebuild if you just added it)")
            return nil
        }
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
}
