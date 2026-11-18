import SwiftUI

// Timing for the café, done the way the sim's browser does it, so the moves match: CSS cubic-bezier easings, WAAPI
// keyframes (the easing over the whole run, keyframes reached linearly) and CSS keyframes (the easing per segment),
// driven by the clock (TimelineView) rather than by SwiftUI's own animations.

/// The drinks tables' pictures and glasses, from the sim's data (`Cafe/cafe_data.json`).
enum DKLoader {
    static func glasses() -> [String: DKGlass] {
        var out: [String: DKGlass] = [:]
        for (k, v) in CafeData.shared.table("dk", "g") {
            guard let g = v as? [String: Any], let rows = g["rows"] as? [[Any]] else { continue }
            func n(_ key: String) -> Double? { (g[key] as? NSNumber)?.doubleValue }
            guard let w = n("w"), let h = n("h"), let top = n("top"), let bottom = n("bottom"), let left = n("left"), let right = n("right") else { continue }
            out[k] = DKGlass(key: k, w: w, h: h, top: top, bottom: bottom, left: left, right: right,
                             rows: rows.map { $0.compactMap { ($0 as? NSNumber)?.doubleValue } }.filter { $0.count == 3 },
                             front: n("front"), floor: n("floor"),
                             src: g["src"] as? String ?? "cf_dk_g_\(k)_src", inm: g["inm"] as? String ?? "cf_dk_g_\(k)_inm")
        }
        return out
    }

    private static func pics(_ table: [String: Any]) -> [String: DKPic] {
        var out: [String: DKPic] = [:]
        for (k, v) in table {
            guard let a = v as? [Any], a.count >= 3, let name = a[0] as? String,
                  let w = (a[1] as? NSNumber)?.doubleValue, let h = (a[2] as? NSNumber)?.doubleValue else { continue }
            out[k] = DKPic(name: name, w: w, h: h)
        }
        return out
    }

    static func pieces() -> [String: DKPic] { pics(CafeData.shared.table("dk", "p")) }
    static func icons() -> [String: DKPic] { pics(CafeData.shared.table("dk", "i")) }
    static func pcs() -> [String: DKPic] { pics(CafeData.shared.table("pc")) }
}

extension DKColour {
    var color: Color {
        let c = rgb
        return Color(.sRGB, red: c.r, green: c.g, blue: c.b, opacity: a)
    }

    /// Part way from one colour to another, as a browser blends them (sRGB, premultiplied).
    static func mix(_ a: DKColour, _ b: DKColour, _ t: Double) -> Color {
        let p = a.rgb, q = b.rgb
        let alpha = a.a + (b.a - a.a) * t
        guard alpha > 0.0001 else { return .clear }
        func m(_ x: Double, _ y: Double) -> Double { (x * a.a + (y * b.a - x * a.a) * t) / alpha }
        return Color(.sRGB, red: m(p.r, q.r), green: m(p.g, q.g), blue: m(p.b, q.b), opacity: alpha)
    }
}

// MARK: - Easing

/// A CSS `cubic-bezier(x1, y1, x2, y2)` (y may overshoot).
struct Ease {
    let x1, y1, x2, y2: Double
    init(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) { self.x1 = x1; self.y1 = y1; self.x2 = x2; self.y2 = y2 }

    static let linear = Ease(0, 0, 1, 1)
    static let ease = Ease(0.25, 0.1, 0.25, 1)
    static let easeIn = Ease(0.42, 0, 1, 1)
    static let easeOut = Ease(0, 0, 0.58, 1)
    static let easeInOut = Ease(0.42, 0, 0.58, 1)
    /// The sim's zoom / step easing.
    static let zoom = Ease(0.45, 0, 0.25, 1)

    func callAsFunction(_ x: Double) -> Double {
        if x <= 0 { return 0 }
        if x >= 1 { return 1 }
        if x1 == y1 && x2 == y2 { return x }
        let cx = 3 * x1, bx = 3 * (x2 - x1) - cx, ax = 1 - cx - bx
        let cy = 3 * y1, by = 3 * (y2 - y1) - cy, ay = 1 - cy - by
        func sx(_ t: Double) -> Double { ((ax * t + bx) * t + cx) * t }
        func dx(_ t: Double) -> Double { (3 * ax * t + 2 * bx) * t + cx }
        var t = x
        for _ in 0..<8 {
            let e = sx(t) - x
            if abs(e) < 1e-6 { return ((ay * t + by) * t + cy) * t }
            let d = dx(t)
            if abs(d) < 1e-6 { break }
            t -= e / d
        }
        var lo = 0.0, hi = 1.0
        t = x
        for _ in 0..<30 {
            let v = sx(t)
            if abs(v - x) < 1e-6 { break }
            if x > v { lo = t } else { hi = t }
            t = (lo + hi) / 2
        }
        return ((ay * t + by) * t + cy) * t
    }
}

/// Keyframes of several numbers at offsets 0...1.
struct Keys {
    let frames: [(Double, [Double])]
    init(_ frames: [(Double, [Double])]) { self.frames = frames }

    private func lerp(_ a: [Double], _ b: [Double], _ u: Double) -> [Double] { zip(a, b).map { $0 + ($1 - $0) * u } }

    /// WAAPI: `p` is already eased over the whole run; keyframes are reached linearly.
    func at(_ p: Double) -> [Double] {
        guard let first = frames.first, let last = frames.last else { return [] }
        if p <= first.0 { return lerpOut(first, frames.count > 1 ? frames[1] : first, p) }
        if p >= last.0 { return frames.count > 1 ? lerpOut(frames[frames.count - 2], last, p) : last.1 }
        for i in 1..<frames.count where p <= frames[i].0 {
            let a = frames[i - 1], b = frames[i]
            return lerp(a.1, b.1, (p - a.0) / max(b.0 - a.0, 1e-9))
        }
        return last.1
    }

    /// Overshooting easings carry on along the end segments.
    private func lerpOut(_ a: (Double, [Double]), _ b: (Double, [Double]), _ p: Double) -> [Double] {
        lerp(a.1, b.1, (p - a.0) / max(b.0 - a.0, 1e-9))
    }

    /// CSS @keyframes: `x` is linear progress; the easing applies to each segment.
    func css(_ x: Double, _ ease: Ease) -> [Double] {
        guard let first = frames.first, let last = frames.last else { return [] }
        if x <= first.0 { return first.1 }
        if x >= last.0 { return last.1 }
        for i in 1..<frames.count where x <= frames[i].0 {
            let a = frames[i - 1], b = frames[i]
            return lerp(a.1, b.1, ease((x - a.0) / max(b.0 - a.0, 1e-9)))
        }
        return last.1
    }
}

/// Progress 0...1 of an animation `t` seconds in (after `delay`), `dur` long.
func phase(_ t: Double, _ dur: Double, delay: Double = 0) -> Double { min(1, max(0, (t - delay) / dur)) }

// MARK: - Clocks

/// Draws `content` with the seconds since `start`, every frame for `length` seconds (then still, at the end).
/// No start: `.infinity` (the end state).
struct CafeClock<Content: View>: View {
    let start: Date?
    let length: Double
    @ViewBuilder let content: (Double) -> Content

    var body: some View {
        let running = start.map { Date().timeIntervalSince($0) < length } ?? false
        TimelineView(.animation(paused: !running)) { _ in
            content(start.map { max(0, Date().timeIntervalSince($0)) } ?? .infinity)
        }
    }
}

/// Plays once when it appears (if `active`), `length` seconds: `content` gets the seconds since, or `.infinity`.
struct CafeOnce<Content: View>: View {
    let active: Bool
    let length: Double
    @ViewBuilder let content: (Double) -> Content
    @State private var start = Date()
    @State private var done = false

    var body: some View {
        TimelineView(.animation(paused: !active || done)) { _ in
            content(!active || done ? .infinity : max(0, Date().timeIntervalSince(start)))
        }
        .onAppear {
            start = Date()
            guard active else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + length + 0.05) { done = true }
        }
    }
}

/// For things that move forever (a bob, bubbles, a glow): `content` gets the time in seconds.
struct CafeLoop<Content: View>: View {
    var paused = false
    @ViewBuilder let content: (Double) -> Content
    var body: some View {
        TimelineView(.animation(paused: paused)) { ctx in
            content(ctx.date.timeIntervalSinceReferenceDate)
        }
    }
}

// MARK: - Little pictures

/// sparkAt: five short gold strokes that pop out and fade (70 x 56, centred on the point), .9 s ease-out.
struct CafeSpark: View {
    let at: CGPoint
    var delay: Double = 0
    var body: some View {
        CafeOnce(active: true, length: delay + 0.95) { t in
            let x = phase(t, 0.9, delay: delay)
            let v = Keys([(0, [0.4, 0]), (0.3, [1.1, 1]), (1, [1.25, 0])]).css(x, .easeOut)
            Canvas { ctx, size in
                var p = Path()
                for (a, b) in [((8.0, 10.0), (18.0, 20.0)), ((35, 2), (35, 15)), ((62, 10), (52, 20)), ((4, 34), (16, 34)), ((66, 34), (54, 34))] {
                    p.move(to: CGPoint(x: a.0, y: a.1)); p.addLine(to: CGPoint(x: b.0, y: b.1))
                }
                ctx.stroke(p, with: .color(Color(hex: "#FFE7A0")), style: StrokeStyle(lineWidth: 4, lineCap: .round))
            }
            .frame(width: 70, height: 56)
            .scaleEffect(t < delay ? 0.4 : v[0])
            .opacity(t < delay || t == .infinity ? 0 : v[1])
        }
        .frame(width: 70, height: 56)
        .position(at)
        .allowsHitTesting(false)
    }
}

/// The striped straw (the sim's strawSVG): a rounded tube, cream with slanted stripes in its colour, a brown outline.
/// Drawn in a 10 x 100 box stretched to the frame, like the SVG.
struct CafeStraw: View {
    let colour: String
    var body: some View {
        Canvas { ctx, size in
            let sx = size.width / 10, sy = size.height / 100
            let tube = Path(roundedRect: CGRect(x: 1.2 * sx, y: 1 * sy, width: 7.6 * sx, height: 98 * sy),
                            cornerSize: CGSize(width: 3.5 * sx, height: 3.5 * sy))
            ctx.fill(tube, with: .color(Color(hex: "#FFF6E8")))
            var stripes = Path()
            let skew = tan(28 * Double.pi / 180) * 10
            for n in -1...8 {
                let v = Double(n) * 16
                stripes.move(to: CGPoint(x: 0, y: v * sy))
                stripes.addLine(to: CGPoint(x: 10 * sx, y: (v - skew) * sy))
                stripes.addLine(to: CGPoint(x: 10 * sx, y: (v + 8 - skew) * sy))
                stripes.addLine(to: CGPoint(x: 0, y: (v + 8) * sy))
                stripes.closeSubpath()
            }
            var inner = ctx
            inner.clip(to: tube)
            inner.fill(stripes, with: .color(Color(hex: DK.strawColours[colour] ?? "#E8705A")))
            ctx.stroke(tube, with: .color(CF.line), lineWidth: 1.6)
        }
    }
}

/// The gift icon on the Give button (the sim's GIFTICO, 20 x 20).
struct CafeGiftIcon: View {
    var body: some View {
        Canvas { ctx, size in
            let k = size.width / 20
            ctx.scaleBy(x: k, y: k)
            let line = Color(hex: "#5A3D29"), red = Color(hex: "#E0644F")
            let box = Path(roundedRect: CGRect(x: 3, y: 8.5, width: 14, height: 9.5), cornerRadius: 1.5)
            ctx.fill(box, with: .color(Color(hex: "#FFE3A8"))); ctx.stroke(box, with: .color(line), lineWidth: 1.6)
            let lid = Path(roundedRect: CGRect(x: 2, y: 6, width: 16, height: 4), cornerRadius: 1.2)
            ctx.fill(lid, with: .color(Color(hex: "#FFF1D2"))); ctx.stroke(lid, with: .color(line), lineWidth: 1.6)
            var ribbon = Path(); ribbon.move(to: CGPoint(x: 10, y: 6)); ribbon.addLine(to: CGPoint(x: 10, y: 18))
            ctx.stroke(ribbon, with: .color(red), lineWidth: 2.6)
            var bow = Path()
            bow.move(to: CGPoint(x: 10, y: 6))
            bow.addCurve(to: CGPoint(x: 5.4, y: 4.8), control1: CGPoint(x: 8.3, y: 2.4), control2: CGPoint(x: 4.6, y: 2.6))
            bow.addCurve(to: CGPoint(x: 10, y: 6), control1: CGPoint(x: 6, y: 6.3), control2: CGPoint(x: 10, y: 6))
            bow.closeSubpath()
            bow.move(to: CGPoint(x: 10, y: 6))
            bow.addCurve(to: CGPoint(x: 14.6, y: 4.8), control1: CGPoint(x: 11.7, y: 2.4), control2: CGPoint(x: 15.4, y: 2.6))
            bow.addCurve(to: CGPoint(x: 10, y: 6), control1: CGPoint(x: 14, y: 6.3), control2: CGPoint(x: 10, y: 6))
            bow.closeSubpath()
            ctx.fill(bow, with: .color(red))
            ctx.stroke(bow, with: .color(line), style: StrokeStyle(lineWidth: 1.3, lineJoin: .round))
        }
    }
}

/// A rectangle that reaches far outside the view above a line (glass px × k), to clip what crosses the rim.
struct CafeAboveLine: Shape {
    let y: CGFloat
    func path(in rect: CGRect) -> Path {
        Path(CGRect(x: -0.6 * rect.width, y: -0.6 * rect.height, width: 2.2 * rect.width, height: y + 0.6 * rect.height))
    }
}

extension View {
    /// The sim's flat CSS drop shadow (`0 y 0 colour`).
    func cafeDrop(_ y: CGFloat, _ color: Color) -> some View { shadow(color: color, radius: 0, x: 0, y: y) }
}
