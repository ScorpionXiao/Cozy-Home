import SwiftUI

/// Little celebrations (Shannon, 15 Nov evening): a sparkle burst on something you just bought, and coins that fly from a
/// finished chore's "done" card into your coin pill while its number counts up.
///
/// Both are drawn from a start time with TimelineView, so they need no state of their own; whoever shows them removes
/// them when they're over (`SparkleBurst.duration`, `FlyingCoins.end(count:)`).

/// A four-pointed sparkle, like the one on the gold coin.
struct SparkleShape: Shape {
    func path(in r: CGRect) -> Path {
        let c = CGPoint(x: r.midX, y: r.midY)
        var p = Path()
        p.move(to: CGPoint(x: c.x, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: c.y), control: c)
        p.addQuadCurve(to: CGPoint(x: c.x, y: r.maxY), control: c)
        p.addQuadCurve(to: CGPoint(x: r.minX, y: c.y), control: c)
        p.addQuadCurve(to: CGPoint(x: c.x, y: r.minY), control: c)
        return p
    }
}

/// Sparkles spraying out from the middle and fading: about 0.9 s from `start`.
struct SparkleBurst: View {
    let start: Date
    var radius: CGFloat = 64
    var count = 10

    static let duration: TimeInterval = 0.9

    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSince(start)
            ZStack {
                if t >= 0, t < Self.duration {
                    ForEach(0..<count, id: \.self) { i in sparkle(i, t) }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func sparkle(_ i: Int, _ t: TimeInterval) -> some View {
        let big: Bool = i % 2 == 0
        let angle: Double = Double(i) / Double(count) * 2 * Double.pi + 0.35
        let p: Double = min(t / 0.6, 1)
        let k: Double = 1 - (1 - p) * (1 - p) * (1 - p)                // ease out
        let reach: Double = (0.2 + 0.8 * k) * (big ? 1 : 0.68)
        let r: CGFloat = radius * CGFloat(reach)
        let grow: Double = min(t / 0.12, 1)
        let size: CGFloat = CGFloat((big ? 24.0 : 15.0) * grow)
        let fade: Double = t < 0.45 ? 1 : max(0, 1 - (t - 0.45) / (Self.duration - 0.45))
        let dx: CGFloat = CGFloat(cos(angle)) * r
        let dy: CGFloat = CGFloat(sin(angle)) * r
        return SparkleShape()
            .fill(Color(hex: "#FFF2B8"))
            .overlay(SparkleShape().stroke(Color(hex: "#B07A1E"), lineWidth: 1.8))
            .frame(width: size, height: size)
            .rotationEffect(.degrees(t * 140))
            .offset(x: dx, y: dy)
            .opacity(fade)
    }
}

/// Gold coins that pop out around `from`, then fly one after another into `to` (screen points, the same space as
/// the view they're drawn in). Coin `i` lands at `landing(i)` seconds after `start`.
struct FlyingCoins: View {
    let from: CGPoint
    let to: CGPoint
    let count: Int
    let start: Date

    static let burst: TimeInterval = 0.22
    static let travel: TimeInterval = 0.55
    static let stagger: TimeInterval = 0.07

    static func landing(_ i: Int) -> TimeInterval { Double(i) * stagger + burst + travel }
    static func end(count: Int) -> TimeInterval { landing(max(count - 1, 0)) + 0.05 }

    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSince(start)
            ZStack {
                ForEach(0..<count, id: \.self) { i in coin(i, t - Double(i) * Self.stagger) }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func coin(_ i: Int, _ t: TimeInterval) -> some View {
        if t >= 0, t < Self.burst + Self.travel {
            let p = position(i, t)
            GoldCoin().frame(width: 30, height: 30)
                .scaleEffect(p.scale)
                .rotation3DEffect(.degrees(p.spin), axis: (x: 0, y: 1, z: 0))
                .position(p.point)
        }
    }

    /// Where coin `i` is `t` seconds into its flight: out to a scatter point around `from`, then a curve into `to`.
    private func position(_ i: Int, _ t: TimeInterval) -> (point: CGPoint, scale: CGFloat, spin: Double) {
        let angle: Double = Double(i) * 2.399                       // golden angle: spread evenly
        let sx: CGFloat = from.x + CGFloat(cos(angle)) * 44
        let sy: CGFloat = from.y + CGFloat(sin(angle)) * 34 - 12
        if t < Self.burst {
            let q: Double = 1 - t / Self.burst
            let k: CGFloat = CGFloat(1 - q * q)
            let point = CGPoint(x: from.x + (sx - from.x) * k, y: from.y + (sy - from.y) * k)
            return (point, 0.55 + 0.45 * k, 0)
        }
        let u: Double = (t - Self.burst) / Self.travel
        let k: CGFloat = CGFloat(u * u)                             // ease in: speeds up into the pill
        let cx: CGFloat = sx + (to.x - sx) * 0.3
        let cy: CGFloat = min(sy, to.y) - 70
        let a: CGFloat = (1 - k) * (1 - k)
        let b: CGFloat = 2 * (1 - k) * k
        let c: CGFloat = k * k
        let point = CGPoint(x: a * sx + b * cx + c * to.x, y: a * sy + b * cy + c * to.y)
        return (point, 1 - 0.3 * k, Double(k) * 360)
    }
}

/// Coins leaving the coin pill for something you just bought (Shannon, 16 Nov: buying should look like spending, not
/// like getting coins): one after another they pop out of `from` (the pill) and drop in an arc into `to` (the piece),
/// shrinking and fading as they go in. Coin `i` leaves at `leaving(i)` seconds after `start`.
struct SpendingCoins: View {
    let from: CGPoint
    let to: CGPoint
    let count: Int
    let start: Date

    static let stagger: TimeInterval = 0.08
    static let travel: TimeInterval = 0.6

    static func leaving(_ i: Int) -> TimeInterval { Double(i) * stagger }
    static func end(count: Int) -> TimeInterval { leaving(max(count - 1, 0)) + travel }

    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSince(start)
            ZStack {
                ForEach(0..<count, id: \.self) { i in coin(i, t - Self.leaving(i)) }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func coin(_ i: Int, _ t: TimeInterval) -> some View {
        if t >= 0, t < Self.travel {
            let p = position(i, t / Self.travel)
            GoldCoin().frame(width: 28, height: 28)
                .scaleEffect(p.scale)
                .rotation3DEffect(.degrees(p.spin), axis: (x: 0, y: 1, z: 0))
                .opacity(p.alpha)
                .position(p.point)
        }
    }

    /// Where coin `i` is at `u` (0...1) of its trip: a curve from the pill, a little up and over, down into the piece.
    private func position(_ i: Int, _ u: Double) -> (point: CGPoint, scale: CGFloat, spin: Double, alpha: Double) {
        let spread = CGFloat((Double(i % 5) - 2) * 9)                   // so they don't all land on one spot
        let endX: CGFloat = to.x + spread
        let endY: CGFloat = to.y
        let k: Double = u * u * (3 - 2 * u)                                // ease in and out
        let ctrlX: CGFloat = (from.x + endX) / 2
        let ctrlY: CGFloat = min(from.y, endY) - 50
        let a = CGFloat((1 - k) * (1 - k))
        let b = CGFloat(2 * (1 - k) * k)
        let c = CGFloat(k * k)
        let point = CGPoint(x: a * from.x + b * ctrlX + c * endX, y: a * from.y + b * ctrlY + c * endY)
        let grow: Double = u < 0.2 ? 0.6 + 2 * u : 1
        let sink: Double = u > 0.6 ? 1 - 0.5 * (u - 0.6) / 0.4 : 1
        let alpha: Double = u < 0.8 ? 1 : max(0, 1 - (u - 0.8) / 0.2)
        return (point, CGFloat(grow * sink), k * 540, alpha)
    }
}

/// A number that counts to its new value when it changes (the coin pills).
struct CountingNumber: View, Animatable {
    var value: Double
    var animatableData: Double {
        get { value }
        set { value = newValue }
    }
    var body: some View { Text(Int(value.rounded()).formatted()) }
}

/// ChatGPT's hand-drawn ✕ or ✓ (`ui_cancel`, `ui_ok`), or a plain circle if the picture is missing.
struct ArtButtonImage: View {
    let name: String
    let size: CGFloat
    let fallback: String
    let color: String

    var body: some View {
        if let image = NodeFactory.image(named: name) {
            Image(uiImage: image).resizable().scaledToFit().frame(width: size, height: size)
        } else {
            Image(systemName: fallback)
                .font(.system(size: size * 0.38, weight: .black))
                .foregroundStyle(.white)
                .frame(width: size, height: size)
                .background(Circle().fill(Color(hex: color)))
                .overlay(Circle().strokeBorder(Color(hex: "#3B3D40"), lineWidth: 2))
        }
    }
}
