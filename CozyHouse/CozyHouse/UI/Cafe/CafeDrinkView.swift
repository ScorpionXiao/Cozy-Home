import SwiftUI

/// A drink in a W x H box, drawn like the sim's dkArt: the glass fitted in (standing on the box's bottom, or centred),
/// the liquid and pieces inside the glass's own shape, the see-through glass over them, and what sits on the rim.
/// `just` (an ingredient key, or "_touch" for the straw / ribbon) plays its "just went in" animation once.
/// Gifts and the gift nook reuse it: `CafeDrinkView(look: drink.look, width: 76, height: 90)`.
struct CafeDrinkView: View, Equatable {
    let look: CafeDrinkLook
    let width: CGFloat
    let height: CGFloat
    var standing = true
    /// What just went in (an ingredient key, or "_touch"): it drops / pours / fills in.
    var just: String? = nil
    /// The liquid's colour before `just` went in (it tints from this).
    var prev: DKColour? = nil
    /// An ingredient being taken out: its pieces float up and fade.
    var leaving: String? = nil
    /// Floats bob and fizz bubbles rise.
    var live = true

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let G = DK.glasses[look.cup] {
                let f = DK.fit(look, G, Double(width), Double(height), standing: standing)
                CafeGlassArt(look: look, G: G, k: f.k, just: just, prev: prev, leaving: leaving, live: live)
                    .frame(width: f.gw, height: f.gh, alignment: .topLeading)
                    .offset(x: f.x, y: f.y)
            }
        }
        .frame(width: width, height: height, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    /// The glass box inside a W x H box (phone px), e.g. where the coins fly to.
    static func glassBox(_ look: CafeDrinkLook, width: CGFloat, height: CGFloat, standing: Bool = true) -> CGRect {
        guard let G = DK.glasses[look.cup] else { return CGRect(x: 0, y: 0, width: width, height: height) }
        let f = DK.fit(look, G, Double(width), Double(height), standing: standing)
        return CGRect(x: f.x, y: f.y, width: f.gw, height: f.gh)
    }
}

/// The glass box: everything in the glass picture's own px, times k (§5.3's layers, back to front).
private struct CafeGlassArt: View {
    let look: CafeDrinkLook
    let G: DKGlass
    let k: Double
    let just: String?
    let prev: DKColour?
    let leaving: String?
    let live: Bool

    var body: some View {
        let L = DK.layout(look, G)
        let col = DK.colour(look)
        let fizz = look.dk == "fizz"
        let justIng = just.flatMap { DK.ings[$0] != nil ? $0 : nil }
        let touchJust = just == "_touch"
        let gw = G.w * k, gh = G.h * k
        let straw = look.touch.flatMap { DK.types[look.dk]?.straw == true && DK.strawColours[$0] != nil ? $0 : nil }
        let front = G.frontOrTop * k
        let dips = L.pieces.filter { $0.lay == .dip }
        let ji = justIng.map(DK.ing)

        ZStack(alignment: .topLeading) {
            // 1 the straw, behind everything
            if let straw { strawView(straw, drop: touchJust) }

            // 2 the inside, in the glass's own shape
            ZStack(alignment: .topLeading) {
                Rectangle().fill(Color(red: 1, green: 250 / 255, blue: 242 / 255).opacity(0.62))
                    .frame(width: gw, height: gh)
                if L.liq {
                    let fill = justIng == "sparkling" || (ji?.c != nil && !DK.hasLiquid(CafeDrinkLook(dk: look.dk, cup: look.cup, adds: look.adds.filter { $0 != justIng })))
                    let tint = !fill && justIng != nil && (ji?.c != nil || justIng == "sparkling") && prev != nil
                    CafeLiquid(look: look, G: G, k: k, liqY: L.liqY, colour: DK.liquidColour(look), prev: tint ? prev : nil,
                               fill: fill, tigerGrow: ji?.tiger == true, live: live)
                        .id(fill ? "fill-\(justIng ?? "")" : "liquid")
                    if let s = DK.surface(look, G, liqY: L.liqY) {
                        CafeSurface(colour: DK.surfaceColour(look), late: fill)
                            .frame(width: s.width * k, height: s.height * k)
                            .position(x: s.midX * k, y: s.midY * k)
                            .id(fill ? "surf-fill-\(justIng ?? "")" : "surf")
                    }
                }
                if let straw { strawView(straw, drop: touchJust).opacity(0.9) }
                ForEach(dips, id: \.id) { o in piece(o, mode: o.k == justIng ? .drop(0.55) : .still) }
                ForEach(L.pieces.filter { $0.lay == .inside }, id: \.id) { o in
                    piece(o, mode: o.k == justIng ? .drop2(from: -(o.y - G.top + o.h * 0.6) * k) : .still, bob: o.fl && live)
                }
                if L.liq {
                    Rectangle().fill(DK.overlayColour(look).color)
                        .frame(width: gw, height: (G.bottom + 1 - L.liqY) * k)
                        .offset(y: L.liqY * k)
                }
            }
            .frame(width: gw, height: gh, alignment: .topLeading)
            .mask(alignment: .topLeading) { CafeImage(name: G.inm).frame(width: gw, height: gh) }

            // 3 what stands up out of the glass, behind its picture (celery)
            ForEach(L.pieces.filter { $0.lay == .under }, id: \.id) { o in piece(o, mode: o.k == justIng ? .drop(0.55) : .still) }
            // 4 the glass
            CafeImage(name: G.src).frame(width: gw, height: gh)
            // 5, 6 the straw and the honey dipper again, over the back of the rim
            if straw != nil || !dips.isEmpty {
                ZStack(alignment: .topLeading) {
                    if let straw { strawView(straw, drop: touchJust) }
                    ForEach(dips, id: \.id) { o in piece(o, mode: o.k == justIng ? .drop(0.55) : .still) }
                }
                .frame(width: gw, height: gh, alignment: .topLeading)
                .clipShape(CafeAboveLine(y: front))
            }
            // 7 what just went in, falling from above the rim
            if let justIng {
                ForEach(Array(L.pieces.filter { $0.k == justIng && $0.lay == .inside }.prefix(2).enumerated()), id: \.element.id) { j, o in
                    piece(o.moved(y: G.top - o.h * 0.1), mode: .fall(delay: Double(j) * 0.06))
                }
                // 8 a syrup, sparkling water or milk pours in
                if L.liq, let d = ji, d.pour || justIng == "sparkling" || d.lt || (d.c != nil && d.pc == nil && d.pcic == nil && d.ic == nil) {
                    CafePour(colour: DK.hsla(col, fizz: fizz, 0.9))
                        .frame(width: gw * 0.035, height: (L.liqY - G.top + G.H * 0.3) * k)
                        .position(x: (G.left + G.iw * 0.5) * k, y: (G.top - G.H * 0.3) * k + (L.liqY - G.top + G.H * 0.3) * k / 2)
                        .id("pour-\(justIng)")
                }
                // 9 a splash
                if L.liq, ["floor", "mid", "pearls"].contains(DK.place(look.dk, justIng).at ?? "") {
                    CafeSplash()
                        .frame(width: G.iw * k, height: G.iw * k * 0.3)
                        .position(x: (G.left + G.iw / 2) * k, y: (L.liqY - G.iw * 0.18) * k + G.iw * k * 0.15)
                        .id("splash-\(justIng)")
                }
            }
            // 10 on the rim
            ForEach(L.pieces.filter { $0.lay == .over }, id: \.id) { o in piece(o, mode: o.k == justIng ? .drop(0.55) : .still) }
            // 11 the ribbon
            if let c = look.touch, DK.types[look.dk]?.straw == false, let bow = DK.pcs["bow_" + c] {
                let b = DK.bowBox(look, G, bow: bow)
                CafeOnce(active: touchJust, length: 0.6) { t in
                    let m = PieceMotion.drop(t, 0.55, h: b.height * k)
                    CafeImage(name: bow.name)
                        .frame(width: b.width * k, height: b.height * k)
                        .offset(y: m.dy).opacity(m.op)
                }
                .position(x: b.midX * k, y: b.midY * k)
                .id("bow-\(c)")
            }
        }
        .frame(width: gw, height: gh, alignment: .topLeading)
    }

    private func strawView(_ colour: String, drop: Bool) -> some View {
        let b = DK.strawBox(look, G)
        return CafeOnce(active: drop, length: 0.55) { t in
            let m = PieceMotion.drop(t, 0.5, h: b.height * k)
            CafeStraw(colour: colour)
                .frame(width: b.width * k, height: b.height * k)
                .rotationEffect(.degrees(10), anchor: .bottom)
                .offset(y: m.dy).opacity(m.op)
        }
        .frame(width: b.width * k, height: b.height * k)
        .position(x: b.midX * k, y: b.midY * k)
        .id("straw-\(colour)")
    }

    private func piece(_ o: DKPiece, mode: PieceMotion.Mode, bob: Bool = false) -> some View {
        DKPieceView(o: o, k: k, mode: mode, bob: bob, leaving: leaving == o.k)
    }
}

extension DKPiece {
    var id: String { "\(k)#\(j)#\(pc)" }
    func moved(y: Double) -> DKPiece {
        DKPiece(k: k, pc: pc, x: x, y: y, w: w, h: h, r: r, flip: flip, lay: lay, fl: fl, op: op, j: j)
    }
}

/// How a piece moves: still, dropping into its place (drop2: inside the glass, from above the rim), dropping from above
/// (drop: rim slices, the dipper, the ribbon, the straw) or falling to the rim (fall).
enum PieceMotion {
    enum Mode: Equatable { case still, drop2(from: Double), drop(Double), fall(delay: Double) }

    /// dkdrop: from −260 % of its height, cubic-bezier(.3, 1.35, .55, 1), opacity 0 → 1 by 12 %.
    static func drop(_ t: Double, _ dur: Double, h: Double) -> (dy: Double, op: Double) {
        guard t.isFinite else { return (0, 1) }
        let x = phase(t, dur), e = Ease(0.3, 1.35, 0.55, 1)
        return (-2.6 * h * (1 - e(x)), x < 0.12 ? min(1, max(0, e(x / 0.12))) : 1)
    }

    static func length(_ m: Mode) -> Double {
        switch m {
        case .still: return 0
        case .drop2: return 0.8
        case .drop(let d): return d + 0.05
        case .fall(let d): return d + 0.3
        }
    }

    static func motion(_ m: Mode, _ t: Double, h: Double) -> (dy: Double, op: Double) {
        guard t.isFinite else {
            if case .fall = m { return (0, 0) }
            return (0, 1)
        }
        switch m {
        case .still: return (0, 1)
        case .drop(let d): return drop(t, d, h: h)
        case .drop2(let from):
            // dkin: .55 s after .22 s, cubic-bezier(.3, 1.3, .5, 1), opacity 1 from 1 %
            if t < 0.22 { return (from, 0) }
            let x = phase(t, 0.55, delay: 0.22), e = Ease(0.3, 1.3, 0.5, 1)
            return (from * (1 - e(x)), x < 0.01 ? min(1, max(0, e(x / 0.01))) : 1)
        case .fall(let delay):
            // dkfall: .26 s ease-in: from −300 % to 0 by 96 %, opacity 0 → 1 by 20 %, gone at 100 %
            if t < delay { return (-3 * h, 0) }
            let x = phase(t, 0.26, delay: delay)
            if x >= 1 { return (0, 0) }
            let dy = Keys([(0, [-3 * h]), (0.96, [0]), (1, [0])]).css(x, .easeIn)[0]
            let op = Keys([(0, [0]), (0.2, [1]), (0.96, [1]), (1, [0])]).css(x, .easeIn)[0]
            return (dy, op)
        }
    }

    /// dkbob: 2.6 s ease-in-out, all in phase: up 7 % of its height at the half.
    static func bob(_ clock: Double, h: Double) -> Double {
        let p = (clock.truncatingRemainder(dividingBy: 2.6)) / 2.6
        return -0.07 * h * (p < 0.5 ? Ease.easeInOut(p / 0.5) : 1 - Ease.easeInOut((p - 0.5) / 0.5))
    }
}

/// One piece: its picture, centre (x, y), mirrored then turned; it may drop in, bob, or float out.
private struct DKPieceView: View {
    let o: DKPiece
    let k: Double
    let mode: PieceMotion.Mode
    let bob: Bool
    let leaving: Bool
    @State private var start = Date()
    @State private var settled = false
    @State private var leaveStart: Date?

    var body: some View {
        let w = o.w * k, h = o.h * k
        let moving = mode != .still && !settled
        TimelineView(.animation(paused: !(bob || moving || leaveStart != nil))) { ctx in
            let t = moving ? max(0, Date().timeIntervalSince(start)) : .infinity
            let (dy, op) = offsets(t, clock: ctx.date.timeIntervalSinceReferenceDate, h: h)
            CafeImage(name: DK.pieces[o.pc]?.name ?? "")
                .frame(width: w, height: h)
                .scaleEffect(x: o.flip ? -1 : 1, y: 1)
                .rotationEffect(.degrees(o.r))
                .offset(y: dy)
                .opacity(op * (o.op > 0 ? o.op : 1))
        }
        .frame(width: w, height: h)
        .position(x: o.x * k, y: o.y * k)
        .onAppear {
            start = Date()
            if mode != .still {
                DispatchQueue.main.asyncAfter(deadline: .now() + PieceMotion.length(mode)) { settled = true }
            }
            if leaving { leaveStart = Date() }
        }
        .onChange(of: leaving) { _, now in leaveStart = now ? Date() : nil }
    }

    private func offsets(_ t: Double, clock: Double, h: Double) -> (Double, Double) {
        let m = PieceMotion.motion(mode, t, h: h)
        var dy = m.dy, op = m.op
        // the bob takes over once a dropped float has landed (.9 s)
        if bob, !(mode != .still && t < 0.9) { dy = PieceMotion.bob(clock, h: h) }
        if let ls = leaveStart {
            let p = Ease.easeIn(min(1, Date().timeIntervalSince(ls) / 0.26))
            dy += -0.7 * h * p
            op *= 1 - p
        }
        return (dy, op)
    }
}

/// The liquid: the band from its top to the inside's bottom, full width (the glass's shape masks it), with a highlight
/// along the top, a sheen across, fizz bubbles and brown sugar's tiger stripes. It may fill from the bottom, or tint.
private struct CafeLiquid: View {
    let look: CafeDrinkLook
    let G: DKGlass
    let k: Double
    let liqY: Double
    let colour: DKColour
    let prev: DKColour?
    let fill: Bool
    let tigerGrow: Bool
    let live: Bool

    var body: some View {
        let gw = G.w * k, bh = (G.bottom + 1 - liqY) * k
        let fizz = look.dk == "fizz", tiger = look.adds.contains { DK.ing($0).tiger }
        CafeOnce(active: fill || prev != nil || tigerGrow, length: 0.95) { t in
            let fillP = fill ? Ease(0.3, 0.7, 0.4, 1)(phase(t, 0.8)) : 1
            let bg: Color = prev.map { DKColour.mix($0, colour, Ease.ease(phase(t, 0.6))) } ?? colour.color
            ZStack(alignment: .topLeading) {
                Rectangle().fill(bg)
                Rectangle().fill(Color.white.opacity(0.55)).frame(height: max(1, bh * 0.02))
                LinearGradient(stops: [.init(color: .white.opacity(0.2), location: 0), .init(color: .clear, location: 0.3),
                                       .init(color: .clear, location: 0.7), .init(color: .black.opacity(0.06), location: 1)],
                               startPoint: .leading, endPoint: .trailing)
                if fizz && live { CafeBubbles(width: gw, height: bh) }
                if tiger {
                    CafeTiger()
                        .mask(alignment: .top) { Rectangle().frame(height: bh * (tigerGrow ? Ease.easeOut(phase(t, 0.9)) : 1)) }
                }
            }
            .frame(width: gw, height: bh)
            .clipped()
            .mask(alignment: .bottom) { Rectangle().frame(height: bh * fillP) }
        }
        .frame(width: gw, height: bh)
        .offset(y: liqY * k)
    }
}

/// Seven bubbles rising through a fizz (2.4 s each, staggered).
private struct CafeBubbles: View {
    let width: Double
    let height: Double
    var body: some View {
        CafeLoop { clock in
            ZStack(alignment: .topLeading) {
                ForEach(0..<7, id: \.self) { i in
                    let d = width * (3 + Double(i % 3) * 1.4) / 100
                    let left = width * Double((9 + i * 13) % 88 + 4) / 100
                    let delay = (Double(i) * 0.41).truncatingRemainder(dividingBy: 2.4)
                    let p = ((clock - delay).truncatingRemainder(dividingBy: 2.4) + 2.4).truncatingRemainder(dividingBy: 2.4) / 2.4
                    let bottom = height * (0.02 + 0.92 * p)
                    let op = Keys([(0, [0]), (0.12, [0.95]), (0.88, [0.85]), (1, [0])]).css(p, .linear)[0]
                    Circle().fill(Color.white.opacity(0.3))
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.9), lineWidth: 1.2))
                        .frame(width: d, height: d)
                        .offset(x: left, y: height - bottom - d)
                        .opacity(op)
                }
            }
            .frame(width: width, height: height, alignment: .topLeading)
        }
    }
}

/// Brown sugar running down the glass: six wavy strokes over the band (a 100 x 100 drawing stretched).
private struct CafeTiger: View {
    var body: some View {
        Canvas { ctx, size in
            let sx = size.width / 100, sy = size.height / 100
            func p(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * sx, y: y * sy) }
            // the sim's paths, with each S written out as a C (its first control point mirrored)
            let curves: [[(Double, Double)]] = [
                [(6, 2), (12, 18), (2, 32), (9, 50), (16, 68), (3, 74), (8, 90)],
                [(24, 0), (20, 16), (30, 28), (24, 46), (18, 64), (29, 66), (23, 80)],
                [(44, 3), (50, 20), (40, 34), (47, 52), (54, 70), (41, 70), (46, 84)],
                [(64, 1), (58, 18), (69, 31), (63, 48), (57, 65), (68, 68), (62, 82)],
                [(83, 2), (89, 19), (79, 33), (86, 52), (93, 71), (80, 74), (85, 88)],
                [(97, 4), (93, 20), (99, 34), (95, 50)],
            ]
            var path = Path()
            for c in curves {
                path.move(to: p(c[0].0, c[0].1))
                var i = 1
                while i + 2 < c.count {
                    path.addCurve(to: p(c[i + 2].0, c[i + 2].1), control1: p(c[i].0, c[i].1), control2: p(c[i + 1].0, c[i + 1].1))
                    i += 3
                }
            }
            ctx.stroke(path, with: .color(Color(red: 112 / 255, green: 54 / 255, blue: 18 / 255).opacity(0.5)),
                       style: StrokeStyle(lineWidth: 7, lineCap: .round))
        }
    }
}

/// The drink's surface: a lighter oval seen from a little above, with a light lower edge and a faint upper one.
private struct CafeSurface: View {
    let colour: DKColour
    let late: Bool
    var body: some View {
        CafeOnce(active: late, length: 0.95) { t in
            Canvas { ctx, size in
                let r = CGRect(origin: .zero, size: size), oval = Path(ellipseIn: r)
                ctx.fill(oval, with: .color(colour.color))
                var inner = ctx
                inner.clip(to: oval)
                var low = Path(r.insetBy(dx: -4, dy: -4)); low.addPath(Path(ellipseIn: r.offsetBy(dx: 0, dy: -1.5)))
                inner.fill(low, with: .color(.white.opacity(0.45)), style: FillStyle(eoFill: true))
                var high = Path(r.insetBy(dx: -4, dy: -4)); high.addPath(Path(ellipseIn: r.offsetBy(dx: 0, dy: 1.5)))
                inner.fill(high, with: .color(Color(red: 90 / 255, green: 61 / 255, blue: 41 / 255).opacity(0.08)), style: FillStyle(eoFill: true))
            }
            .opacity(late ? Ease.ease(phase(t, 0.3, delay: 0.6)) : 1)
        }
    }
}

/// A syrup / sparkling water / milk pouring in: grows down from the top, then fades (.7 s ease-in).
private struct CafePour: View {
    let colour: DKColour
    var body: some View {
        CafeOnce(active: true, length: 0.75) { t in
            let v = Keys([(0, [0, 1]), (0.45, [1, 1]), (1, [1, 0])]).css(phase(t, 0.7), .easeIn)
            RoundedRectangle(cornerRadius: 3).fill(colour.color)
                .scaleEffect(x: 1, y: t.isFinite ? v[0] : 1, anchor: .top)
                .opacity(t.isFinite ? v[1] : 0)
        }
    }
}

/// Four white strokes splashing up from the surface (.5 s after .55 s, ease-out).
private struct CafeSplash: View {
    var body: some View {
        CafeOnce(active: true, length: 1.1) { t in
            let x = phase(t, 0.5, delay: 0.55)
            let op = Keys([(0, [0]), (0.35, [1]), (1, [0])]).css(x, .easeOut)[0]
            let mv = Keys([(0, [0.3, 0.6]), (1, [-0.3, 1.1])]).css(x, .easeOut)
            GeometryReader { g in
                Canvas { ctx, size in
                    let s = size.width / 100
                    var p = Path()
                    for (a, b) in [((30.0, 26.0), (22.0, 8.0)), ((44, 22), (42, 2)), ((56, 22), (58, 2)), ((70, 26), (78, 8))] {
                        p.move(to: CGPoint(x: a.0 * s, y: a.1 * s)); p.addLine(to: CGPoint(x: b.0 * s, y: b.1 * s))
                    }
                    ctx.stroke(p, with: .color(.white.opacity(0.95)), style: StrokeStyle(lineWidth: 5 * s, lineCap: .round))
                }
                .scaleEffect(mv[1])
                .offset(y: mv[0] * g.size.height)
            }
            .opacity(t < 0.55 || !t.isFinite ? 0 : op)
        }
    }
}
