import SwiftUI

/// A bouquet in a W x H box, drawn like the sim's `art(look, 'flowers', W, H)`: the back of the paper, the stems
/// (each with its stretched slice running down to the tie point), the paper's front flaps and the bow, fitted in
/// (centred, or standing on the box's bottom edge).
/// Gifts and the gift nook reuse it: `CafeBouquetView(look: bouquet.look, width: 76, height: 90, standing: true)`.
struct CafeBouquetView: View, Equatable {
    let look: CafeBouquetLook
    let width: CGFloat
    let height: CGFloat
    var standing = false

    var body: some View {
        let L = FL.layers(look)
        let f = FL.fit(L, Double(width), Double(height), standing: standing)
        ZStack(alignment: .topLeading) {
            ForEach(L) { l in
                FLLayerImage(layer: l, rect: FL.rect(l, k: f.k, ox: f.ox, oy: f.oy))
            }
        }
        .frame(width: width, height: height, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    /// The box the bouquet's pictures cover inside the W x H box (their own, unturned boxes).
    static func box(_ look: CafeBouquetLook, width: CGFloat, height: CGFloat, standing: Bool = false) -> CGRect {
        let L = FL.layers(look)
        let f = FL.fit(L, Double(width), Double(height), standing: standing)
        return L.map { FL.rect($0, k: f.k, ox: f.ox, oy: f.oy) }.reduce(CGRect.null) { $0.union($1) }
    }
}

/// One layer of a bouquet in its box (board px or the art box's px), turned about its origin. Place it with
/// `.position(x: rect.midX, y: rect.midY)` (it does that itself) inside a top-leading ZStack.
struct FLLayerImage: View {
    let layer: FLLayer
    let rect: CGRect
    var lifted = false          // the stem being dragged: a soft shadow under it
    /// While it flies in: scaled about its origin, moved, faded.
    var scale = 1.0
    var offset = CGSize.zero
    var fade = 1.0

    var body: some View {
        let anchor = UnitPoint(x: layer.ox, y: layer.oy)
        picture
            .frame(width: rect.width, height: rect.height)
            .mask { if layer.clip { ConeFrontClip() } else { Rectangle() } }
            .shadow(color: lifted ? Color(red: 60 / 255, green: 35 / 255, blue: 20 / 255).opacity(0.38) : .clear, radius: 2.5, x: 0, y: 6)
            .rotationEffect(.degrees(layer.r), anchor: anchor)
            .scaleEffect(scale, anchor: anchor)
            .offset(offset)
            .opacity((layer.out ? 0.35 : 1) * min(1, max(0, fade)))
            .position(x: rect.midX, y: rect.midY)
            .accessibilityHidden(true)
    }

    @ViewBuilder private var picture: some View {
        if let name = layer.asset, let image = UIImage(named: name) {
            Image(uiImage: image).resizable().interpolation(.high)
        } else {
            Color.clear
        }
    }
}

/// The old single cone's front, drawn again only below its fold: `polygon(0 18%, 48.5% 42.5%, 100% 17.5%, 100% 100%, 0 100%)`.
private struct ConeFrontClip: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY + 0.18 * r.height))
        p.addLine(to: CGPoint(x: r.minX + 0.485 * r.width, y: r.minY + 0.425 * r.height))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + 0.175 * r.height))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

/// A handwritten kraft card (the note on the bouquet and on the finished bouquet board).
struct CafeKraftCard: View {
    let text: String
    let width: CGFloat
    let size: CGFloat
    var padding = EdgeInsets(top: 5, leading: 6, bottom: 6, trailing: 6)

    var body: some View {
        Text(text)
            .font(CF.note(size))
            .foregroundStyle(CF.ink)
            .lineSpacing(0)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(padding)
            .frame(width: width, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 4)
                    .fill(RadialGradient(colors: [Color(hex: "#F2DDB4"), Color(hex: "#E4C694")], center: UnitPoint(x: 0.3, y: 0.2),
                                         startRadius: 0, endRadius: width * 0.9))
                    .cafeDrop(2, CF.line.opacity(0.25))
            )
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(CF.soft, lineWidth: 1.5))
    }
}
