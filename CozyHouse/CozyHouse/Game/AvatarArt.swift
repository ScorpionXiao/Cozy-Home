import SwiftUI
import UIKit

/// Turns a player's `AvatarLook` into pictures: the layers from Assets.xcassets/Onboarding are
/// drawn on top of each other once, then kept, so rooms, the tree and the menus all share them.
enum AvatarArt {
    /// Space above the character box, so tall hair (the top bun) isn't cut off.
    static let topMargin: CGFloat = 36
    /// The finished picture, in points. The feet stand on its bottom edge.
    static let canvas = CGSize(width: AvatarLook.box.width, height: 380)

    private static var cache: [String: UIImage] = [:]

    /// The whole character, standing.
    static func image(_ look: AvatarLook, _ variant: AvatarLook.Variant = .front) -> UIImage {
        let key = cacheKey(look, variant.rawValue)
        if let cached = cache[key] { return cached }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        format.opaque = false
        if let preset = look.preset {
            let picture = UIGraphicsImageRenderer(size: canvas, format: format).image { _ in
                drawPreset(preset, variant)
            }
            cache[key] = picture
            return picture
        }
        let picture = UIGraphicsImageRenderer(size: canvas, format: format).image { context in
            let cg = context.cgContext
            for layer in look.layers(variant) {
                guard let part = NodeFactory.image(named: layer.asset) else { continue }
                let frame = layer.frame.offsetBy(dx: 0, dy: topMargin)
                if layer.tilt == 0 {
                    part.draw(in: frame)
                } else {
                    cg.saveGState()
                    cg.translateBy(x: frame.midX, y: frame.midY)
                    cg.rotate(by: layer.tilt * .pi / 180)
                    part.draw(in: CGRect(x: -frame.width / 2, y: -frame.height / 2, width: frame.width, height: frame.height))
                    cg.restoreGState()
                }
            }
        }
        cache[key] = picture
        return picture
    }

    /// Head and hair only, for the small round portraits.
    static func face(_ look: AvatarLook) -> UIImage {
        let key = cacheKey(look, "face")
        if let cached = cache[key] { return cached }
        let whole = image(look)
        let crop = CGRect(x: 20, y: topMargin - 16, width: 260, height: 250)
        let scaled = CGRect(x: crop.minX * whole.scale, y: crop.minY * whole.scale,
                            width: crop.width * whole.scale, height: crop.height * whole.scale)
        var picture = whole
        if let cut = whole.cgImage?.cropping(to: scaled) {
            picture = UIImage(cgImage: cut, scale: whole.scale, orientation: .up)
        }
        cache[key] = picture
        return picture
    }

    /// A ready-made character, drawn on the same canvas as a layered one (feet at the bottom of the
    /// character box, centred), so every menu, portrait and room shows it at the same size and place.
    /// Thinking uses the front picture.
    private static let presetHeight: CGFloat = 352
    private static let presetFeet: CGFloat = topMargin + 340

    private static func drawPreset(_ preset: PlayerCharacter, _ variant: AvatarLook.Variant) {
        let view: PlayerCharacter.View
        switch variant {
        case .back: view = .back
        case .left: view = .left
        case .right: view = .right
        case .front, .thinking: view = .front
        }
        guard let art = NodeFactory.image(named: preset.picture(view)) ?? NodeFactory.image(named: preset.picture(.front))
        else { return }
        let height = presetHeight
        let width = height * art.size.width / max(art.size.height, 1)
        art.draw(in: CGRect(x: (canvas.width - width) / 2, y: presetFeet - height, width: width, height: height))
    }

    private static func cacheKey(_ look: AvatarLook, _ part: String) -> String {
        if let preset = look.preset { return "preset.\(preset.id).\(part)" }
        return "\(look.skin).\(look.hair).\(look.hairColor).\(look.eyes).\(look.mouth).\(look.outfit).\(look.accs.sorted()).\(part)"
    }
}

/// A character in a menu, `width` points wide. Its frame is the design's 300 x 370 character box,
/// so the positions from the onboarding design can be used as they are.
struct AvatarView: View {
    let look: AvatarLook
    var width: CGFloat
    var variant: AvatarLook.Variant = .front

    var body: some View {
        let s = width / AvatarLook.box.width
        Image(uiImage: AvatarArt.image(look, variant))
            .resizable()
            .frame(width: width, height: AvatarArt.canvas.height * s)
            .offset(y: -AvatarArt.topMargin * s)
            .frame(width: width, height: AvatarLook.box.height * s, alignment: .top)
            .accessibilityHidden(true)
    }
}

/// A round portrait: the character's head on a soft background.
struct AvatarFace: View {
    let look: AvatarLook?
    var size: CGFloat = 42
    var fallback: String = "c2_you"     // picture for players who haven't made a character

    var body: some View {
        Group {
            if let look {
                Image(uiImage: AvatarArt.face(look)).resizable().scaledToFit()
                    .padding(.top, size * 0.06)
            } else if let image = NodeFactory.image(named: fallback) {
                // The stock characters are full-body pictures: show the top (the head).
                Image(uiImage: image).resizable()
                    .frame(width: size * 1.25, height: size * 1.25 * image.size.height / max(image.size.width, 1))
                    .frame(width: size, height: size, alignment: .top)
            } else {
                Color.clear
            }
        }
        .frame(width: size, height: size)
        .background(Color(hex: "#FFECBD"))
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}
