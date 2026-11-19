import SpriteKit
import UIKit

/// The scrapbook's things in a room, drawn by RoomScene from `RoomSnapshot.extras` (see ScrapbookStore):
///
/// - the big deck: the pile of papers and crayons lying on the floor (tap: the scrapbook), and a tag on the
///   noticeboard painted on the trunk (tap the board: the noticeboard up close). The painting itself isn't touched.
/// - a bedroom: the gift nook (the café sim's striped shelf) on the trunk, with a red count of new drawings, glowing
///   when you're bringing one; and saved drawings hung up on the trunk.
///
/// Every prop has a name; tapping it (when not decorating) calls `RoomScene.onProp` with that name.
struct ScrapProp {
    enum Layer { case floor, wall, top }
    let name: String?
    let node: SKNode
    let layer: Layer
}

extension NodeFactory {
    /// Both big deck pictures are 1024 x 1536 with the same noticeboard painted on the trunk, in slightly different places.
    private static let deckBoards: [String: CGRect] = [
        "c2bg_deck_plaza": CGRect(x: 402, y: 285, width: 195, height: 185),
        "c2bg_deck_terraces": CGRect(x: 435, y: 262, width: 215, height: 188),
    ]

    static func scrapbookProps(_ extras: RoomExtras, camera: RoomCamera) -> [ScrapProp] {
        var props: [ScrapProp] = []

        // The big deck
        if extras.scrapbook {
            let (center, width) = pileSpot(camera)
            let pile = SKNode()
            pile.position = center
            if let image = image(named: "scrapbook_pile") {
                let sprite = SKSpriteNode(texture: SKTexture(image: image))
                sprite.size = CGSize(width: width, height: width * image.size.height / max(image.size.width, 1))
                pile.addChild(sprite)
                let tag = labelTag("Scrapbook", fill: SKColor(hex: "#FFFBF0"), ink: SKColor(hex: "#6B4226"),
                                   edge: SKColor(hex: "#DFBA72"), size: 30)
                tag.position = CGPoint(x: 0, y: sprite.size.height / 2 + 34)
                tag.run(.repeatForever(.sequence([.moveBy(x: 0, y: 6, duration: 1.4), .moveBy(x: 0, y: -6, duration: 1.4)])))
                pile.addChild(tag)
            }
            pile.zPosition = 10_000                     // on the floor (over rugs), under all furniture
            props.append(ScrapProp(name: "scrapbook", node: pile, layer: .floor))

            let px = deckBoards[camera.view.img] ?? deckBoards["c2bg_deck_plaza"]!
            let a = picturePoint(px.minX, px.minY, camera), b = picturePoint(px.maxX, px.maxY, camera)
            let rect = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
            let hit = SKShapeNode(rect: rect)               // invisible: the board is the painting's own
            hit.fillColor = .clear
            hit.strokeColor = .clear
            props.append(ScrapProp(name: "board", node: hit, layer: .wall))
            if let tag = extras.board, tag.pages > 0 {
                let text = tag.fresh > 0 ? "\(tag.fresh) new" : (tag.pages == 1 ? "1 page" : "\(tag.pages) pages")
                let chip = labelTag(text, fill: SKColor(hex: tag.fresh > 0 ? "#E9763D" : "#FFFBF0"),
                                    ink: tag.fresh > 0 ? .white : SKColor(hex: "#6B4226"),
                                    edge: SKColor(hex: tag.fresh > 0 ? "#3B3D40" : "#8A5A35"), size: 26)
                chip.position = CGPoint(x: rect.maxX - 6, y: rect.maxY + 6)
                chip.zPosition = 5
                if tag.fresh > 0 {
                    chip.run(.repeatForever(.sequence([.scale(to: 1.08, duration: 0.7), .scale(to: 1, duration: 0.7)])))
                }
                props.append(ScrapProp(name: nil, node: chip, layer: .top))
            }
        }

        // A bedroom: the gift nook, on the trunk to the right of the shelf
        if let nook = extras.nook {
            let wallZ = Treehouse.grid.wallZ
            let upm = camera.unitsPerMetre(atZ: wallZ)
            let node = SKNode()
            node.position = camera.point(x: 0.86, y: 0.95, z: wallZ)      // bottom middle
            node.zPosition = 100                                            // in front of other wall pieces
            let width = 0.5 * upm
            var height = width * 1.74
            if let image = image(named: "gift_nook") {
                height = width * image.size.height / max(image.size.width, 1)
                if nook.glow {
                    let glow = SKShapeNode(ellipseOf: CGSize(width: width * 1.9, height: height * 1.35))
                    glow.fillColor = SKColor(red: 1, green: 0.88, blue: 0.5, alpha: 0.55)
                    glow.strokeColor = .clear
                    glow.position = CGPoint(x: 0, y: height / 2)
                    glow.run(.repeatForever(.sequence([.fadeAlpha(to: 0.15, duration: 0.75), .fadeAlpha(to: 0.6, duration: 0.75)])))
                    node.addChild(glow)
                }
                let sprite = SKSpriteNode(texture: SKTexture(image: image))
                sprite.anchorPoint = CGPoint(x: 0.5, y: 0)
                sprite.size = CGSize(width: width, height: height)
                node.addChild(sprite)
            }
            if nook.waiting > 0 {
                let badge = SKShapeNode(circleOfRadius: 17)
                badge.fillColor = SKColor(hex: "#E0563B")
                badge.strokeColor = SKColor(hex: "#FFF8EC")
                badge.lineWidth = 4
                badge.position = CGPoint(x: width / 2, y: height - 4)
                let n = SKLabelNode(fontNamed: "GrandstanderThin-Bold")
                n.text = "\(nook.waiting)"
                n.fontSize = 22
                n.fontColor = .white
                n.verticalAlignmentMode = .center
                badge.addChild(n)
                badge.run(.repeatForever(.sequence([.moveBy(x: 0, y: 8, duration: 0.9), .moveBy(x: 0, y: -8, duration: 0.9)])))
                node.addChild(badge)
            }
            if nook.glow || nook.waiting > 0 {
                let bubble = labelTag(nook.glow ? "Tap their gift nook" : "Something for you!", fill: SKColor(hex: "#FFF8EC"),
                                      ink: SKColor(hex: "#6B4226"), edge: SKColor(hex: "#8A5A35"), size: 26)
                bubble.position = CGPoint(x: 0, y: height + 40)
                node.addChild(bubble)
            }
            props.append(ScrapProp(name: "nook", node: node, layer: .wall))
        }

        // Saved drawings hung up (bedrooms)
        for (i, hung) in extras.hung.prefix(RoomExtras.wallSpots.count).enumerated() {
            let spot = RoomExtras.wallSpots[i]
            let wallZ = Treehouse.grid.wallZ
            let upm = camera.unitsPerMetre(atZ: wallZ)
            let size = CGSize(width: CGFloat(spot.w) * upm, height: CGFloat(spot.h) * upm)
            let node = SKNode()
            node.position = camera.point(x: spot.x, y: spot.y, z: wallZ)
            node.zPosition = 50
            let frame = SKShapeNode(rectOf: CGSize(width: size.width + 10, height: size.height + 10), cornerRadius: 3)
            frame.fillColor = SKColor(hex: "#E7AF68")
            frame.strokeColor = SKColor(hex: "#7A4E2A")
            frame.lineWidth = 3
            node.addChild(frame)
            if let picture = UIImage(data: hung.image) {
                let sprite = SKSpriteNode(texture: SKTexture(image: picture))
                sprite.size = size
                node.addChild(sprite)
            }
            let tack = SKShapeNode(circleOfRadius: 7)
            tack.fillColor = SKColor(hex: "#E8553F")
            tack.strokeColor = SKColor(hex: "#7A4E2A")
            tack.lineWidth = 2
            tack.position = CGPoint(x: 0, y: size.height / 2 + 2)
            node.addChild(tack)
            props.append(ScrapProp(name: "hung:" + hung.id, node: node, layer: .wall))
        }
        return props
    }

    /// Where the pile lies: on the plaza, on the floor in front and to the right of the starter set; on the
    /// terraces, on the upper left terrace beside the trunk.
    private static func pileSpot(_ camera: RoomCamera) -> (CGPoint, CGFloat) {
        if camera.view.img == "c2bg_deck_terraces" {
            return (picturePoint(305, 600, camera), pictureLength(165, camera))
        }
        let x = 0.95, z = 0.1
        return (camera.point(x: x, z: z), CGFloat(0.8) * camera.unitsPerMetre(atZ: z))
    }

    /// A point in the room picture's own pixels (1024 x 1536, y down) in scene coordinates.
    private static func picturePoint(_ px: CGFloat, _ py: CGFloat, _ camera: RoomCamera) -> CGPoint {
        let f = camera.backgroundFrame
        return CGPoint(x: f.minX + px / 1024 * f.width, y: f.maxY - py / 1536 * f.height)
    }

    private static func pictureLength(_ px: CGFloat, _ camera: RoomCamera) -> CGFloat {
        px / 1024 * camera.backgroundFrame.width
    }

    /// A small rounded label (the treehouse's cream and honey).
    private static func labelTag(_ text: String, fill: SKColor, ink: SKColor, edge: SKColor, size: CGFloat) -> SKNode {
        let label = SKLabelNode(fontNamed: "GrandstanderThin-Bold")
        label.text = text
        label.fontSize = size
        label.fontColor = ink
        label.verticalAlignmentMode = .center
        label.horizontalAlignmentMode = .center
        let w = label.frame.width + size * 1.1, h = size * 1.6
        let box = SKShapeNode(rectOf: CGSize(width: w, height: h), cornerRadius: h / 2.4)
        box.fillColor = fill
        box.strokeColor = edge
        box.lineWidth = 4
        box.addChild(label)
        return box
    }
}
