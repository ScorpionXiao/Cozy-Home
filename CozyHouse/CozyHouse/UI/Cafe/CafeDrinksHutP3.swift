import SwiftUI

// The drinks hut as P3 (Shannon, 19 Nov; design project drinks-hut-p3-preview.html). Testers tapped the "Choose a drink
// to make" pill instead of the drinks, and half the screen was the empty front of the counter. Now:
// - the four drinks stand on wooden stands with hanging paper name tags, and hop in turn;
// - a chalkboard hangs by the tree ("Tap a drink"), rubbed out and rewritten at each step (a sign, not a button);
// - the glasses drop onto the same stands, the tags flipped over to their prices;
// - the ingredients sit on saucers along the counter in two rows you swipe, each with a label and its price; a picked
//   one stays where it is (its saucer glows, its label turns green with a tick) while its icon hops into the glass;
// - the drink is made on the gingham mat in front, under the counter, so the counter fills the bottom of the screen;
// - a step change clears the old things first (they lift away or sink into the counter), then the new ones land.
// Serving (the coins, the tray with the recipe card, Take a sip / Give) is unchanged (CafeServe.swift).
//
// The art is ChatGPT's (Laksh Family, "Treehouse art A (Claude)"): cf_dk_p3_scene, _stand, _tag, _saucer, _chalkboard.
// Everything is on the café's 375 x 812 board; places in CafeHutModel.P3.

private typealias P3 = CafeHutModel.P3

/// How a thing arrives at a step, and how it leaves.
private enum P3Enter { case drop(Double), flip(Double), fade, none }
private enum P3Exit { case lift(Double), sink, flip, fade }

private struct P3Item: Identifiable {
    let id: String
    let box: CGRect
    let z: Double
    var key: String? = nil          // glides when it moves (dkFlip)
    var isWork = false              // the glass on the mat
    var chrome = false              // hidden under the serving tray
    var enter: P3Enter = .fade
    var exit: P3Exit = .fade
    let view: AnyView
}

struct CafeDrinksHutP3: View {
    @ObservedObject var hut: CafeHutModel
    @EnvironmentObject var store: HouseStore
    var character: String?
    /// When you last dragged the ingredients yourself (the swipe hint stops).
    @State private var draggedAt: Date?

    /// The new step's things start landing this long after a step change.
    static let land = 0.4

    var body: some View {
        TimelineView(.animation(paused: !running(Date()))) { _ in
            screen(Date())
        }
        .frame(width: 375, height: 812, alignment: .topLeading)
        .coordinateSpace(name: "hutP3")
    }

    private func running(_ now: Date) -> Bool {
        if let g = hut.go, now.timeIntervalSince(g.start) < CafeHutModel.T + 0.1 { return true }
        if let f = hut.flip, now.timeIntervalSince(f.start) < f.duration { return true }
        if hut.pay != nil || hut.press != nil { return true }
        if let h = hut.hop, now.timeIntervalSince(h) < 0.6 { return true }
        if let b = hut.buttonPop, now.timeIntervalSince(b) < 0.4 { return true }
        if let r = hut.rowsAt, now.timeIntervalSince(r) < 3.2 { return true }
        if hut.flyIcon != nil { return true }
        return false
    }

    // MARK: The screen

    private func screen(_ now: Date) -> some View {
        let c = hut.counter
        let goT = hut.go.map { now.timeIntervalSince($0.start) }
        let items = self.items(c, now: now)
        let ids = Set(items.map(\.id))
        let oldIDs: Set<String> = hut.go.map { Set(self.items($0.from, now: now, ghost: true).map(\.id)) } ?? []
        let ghosts: [P3Item] = {
            guard let g = hut.go, let t = goT, t < 0.45 else { return [] }
            return self.items(g.from, now: now, ghost: true).filter { !ids.contains($0.id) && !(g.keepWork && $0.isWork) }
        }()
        let serving = hut.serve != nil

        return ZStack(alignment: .topLeading) {
            scene.zIndex(0)
            chalkboard(c).zIndex(1)
            me(c, goT: goT).zIndex(2)
            scene.mask(alignment: .topLeading) { Rectangle().frame(width: 375, height: 812 - 478).offset(y: 478) }.zIndex(3)
            ForEach(items) { it in
                placed(it, now: now, goT: goT, stays: oldIDs.contains(it.id), serving: serving).zIndex(it.z)
            }
            ForEach(ghosts) { it in
                leaving(it, t: goT ?? 1).zIndex(it.z - 0.5)
            }
            if let f = hut.flyIcon { flyIcon(f, now: now).zIndex(13) }
            ForEach(hut.sparks) { s in CafeSpark(at: s.at, delay: s.delay) }.zIndex(13)
            mainButton(c, now: now, goT: goT)
                .opacity(serving ? 0 : 1)
                .allowsHitTesting(!serving)
                .zIndex(15)
            if let pay = hut.pay { coins(pay, now: now).zIndex(40) }
        }
        .frame(width: 375, height: 812, alignment: .topLeading)
    }

    /// A thing in its box, landing (a step change), gliding (dkFlip) or hidden under the serving tray.
    private func placed(_ it: P3Item, now: Date, goT: Double?, stays: Bool, serving: Bool) -> some View {
        var dy = 0.0, op = 1.0, turn = 0.0, sc = 1.0, dx = 0.0
        if let t = goT, !stays, !(it.isWork && hut.go?.keepWork == true) {
            switch it.enter {
            case .drop(let d):
                let p = phase(t, 0.42, delay: Self.land + d)
                dy = -28 * (1 - Ease(0.3, 1.35, 0.5, 1)(p))
                op = min(1, p * 1.8)
            case .flip(let d):
                let p = phase(t, 0.24, delay: 0.16 + d)
                turn = -90 * (1 - Ease.easeOut(p))
                op = p > 0 ? 1 : 0
            case .fade:
                op = Ease.ease(phase(t, 0.3, delay: Self.land))
            case .none:
                break
            }
        }
        // the glass rises off the mat and grows when you start adding things (and goes back down for ‹ Cup)
        if it.isWork, let g = hut.go, let t = goT {
            let a = P3.workBox(g.from.step), b = it.box
            if a != b {
                let p = Ease(0.4, 0.1, 0.3, 1)(phase(t, 0.62, delay: 0.08))
                let m = (dx: Double(a.midX - b.midX), dy: Double(a.maxY - b.maxY), sc: Double(a.height / b.height))
                let v = Keys([(0, [m.dx, m.dy, m.sc]), (0.5, [m.dx * 0.45, m.dy * 0.45 - 24, (m.sc + 1) / 2 * 1.03]), (1, [0, 0, 1])]).at(p)
                dx += v[0]; dy += v[1]; sc = v[2]
            }
        }
        if let k = it.key, let f = hut.flip, let m = f.moves[k] {
            let p = Ease(0.4, 0.1, 0.3, 1)(phase(now.timeIntervalSince(f.start), f.duration))
            let v = Keys([(0, [m.dx, m.dy, m.sc]), (0.45, [m.dx * 0.4, m.dy * 0.4 - 36, (m.sc + 1) / 2]), (1, [0, 0, 1])]).at(p)
            dx += v[0]; dy += v[1]; sc = v[2]
        }
        let hidden = serving && (it.chrome || it.isWork)
        return it.view
            .frame(width: it.box.width, height: it.box.height)
            .rotation3DEffect(.degrees(turn), axis: (0, 1, 0), perspective: 0.6)
            .scaleEffect(sc, anchor: .bottom)
            .offset(x: dx, y: dy)
            .opacity(hidden ? 0 : op)
            .allowsHitTesting(!hidden && op > 0.5)
            .position(x: it.box.midX, y: it.box.midY)
    }

    /// The old step's things going: lifting off their stands, sinking into the counter, a tag turning over.
    private func leaving(_ it: P3Item, t: Double) -> some View {
        var dy = 0.0, op = 1.0, turn = 0.0
        switch it.exit {
        case .lift(let d):
            let p = Ease.easeIn(phase(t, 0.26, delay: d))
            dy = -40 * p; op = 1 - p
        case .sink:
            let p = Ease.easeIn(phase(t, 0.26))
            dy = 16 * p; op = 1 - p
        case .flip:
            let p = phase(t, 0.16)
            turn = 90 * Ease.easeIn(p); op = p < 1 ? 1 : 0
        case .fade:
            op = 1 - Ease.ease(phase(t, 0.24))
        }
        return it.view
            .frame(width: it.box.width, height: it.box.height)
            .rotation3DEffect(.degrees(turn), axis: (0, 1, 0), perspective: 0.6)
            .offset(y: dy)
            .opacity(op)
            .allowsHitTesting(false)
            .position(x: it.box.midX, y: it.box.midY)
    }

    // MARK: The stage

    /// The hut (ChatGPT's P3 scene), filling the board's height; the sides are cut a little.
    private var scene: some View {
        CafeImage(name: "cf_dk_p3_scene")
            .frame(width: 421.3, height: 812)
            .offset(x: -23.15)
            .frame(width: 375, height: 812, alignment: .topLeading)
            .clipped()
            .allowsHitTesting(false)
    }

    /// You, behind the counter (the counter's front is drawn again over your legs). While the drink is mixed you step
    /// aside to the left, under the chalkboard, and watch the glass.
    private func me(_ c: CafeHutModel.Counter, goT: Double?) -> some View {
        func spot(_ s: CafeHutModel.Step) -> CGPoint { s == .mix || s == .touch ? CGPoint(x: 86, y: 328) : CGPoint(x: 223, y: 292) }
        let a = hut.go.map { spot($0.from.step) } ?? spot(c.step), b = spot(c.step)
        let p = goT.map { Ease(0.4, 0.1, 0.3, 1)(phase($0, 0.6, delay: 0.05)) } ?? 1
        let picture = character.flatMap { Characters.named($0)?.picture(.front) } ?? "cf_spr_c2_you"
        let aspect = UIImage(named: picture).map { $0.size.width / max($0.size.height, 1) } ?? 0.73
        let h: CGFloat = 228, w = h * aspect
        return CafeImage(name: picture)
            .frame(width: w, height: h)
            .position(x: a.x + (b.x - a.x) * p, y: a.y + (b.y - a.y) * p + h / 2)
            .allowsHitTesting(false)
    }

    private func chalkboard(_ c: CafeHutModel.Counter) -> some View {
        let say = chalk(c)
        return ZStack(alignment: .topLeading) {
            CafeImage(name: "cf_dk_p3_chalkboard").frame(width: 172, height: 157)
            ChalkWriting(title: say.title, sub: say.sub, cup: say.cup)
                .frame(width: 126, height: 74)
                .position(x: 172 * 0.495, y: 157 * 0.627)
        }
        .frame(width: 172, height: 157)
        .position(x: 6 + 86, y: 200 + 78.5)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
    }

    private static let lines = ["tea": "gentle and soothing", "boba": "chewy, sweet and fun", "juice": "bright and fruity",
                                "fizz": "sparkling and fruity"]

    /// What the chalkboard says at each step.
    private func chalk(_ c: CafeHutModel.Counter) -> (title: String, sub: String?, cup: Bool) {
        switch c.step {
        case .pick:
            guard let i = c.i else { return ("Tap a drink", nil, true) }
            let k = DK.order[i]
            return (DK.types[k]?.n ?? k, Self.lines[k], false)
        case .cup: return ("Pick a glass", "free, or a fancier one", false)
        case .mix: return ("Add what you like", "pay when you serve", false)
        case .touch: return ("Make it yours", hut.type.straw ? "free · a straw" : "free · a ribbon", false)
        }
    }

    // MARK: Each step's things

    private func items(_ c: CafeHutModel.Counter, now: Date, ghost: Bool = false) -> [P3Item] {
        var out: [P3Item] = []
        let type = DK.types[c.type] ?? DK.types["tea"]!
        let live = !ghost
        switch c.step {
        case .pick:
            out += stands()
            for (j, k) in DK.order.enumerated() {
                let name = (DK.types[k]?.n ?? k).replacingOccurrences(of: " ", with: "\n")   // one word a line
                if j != c.i {
                    out.append(P3Item(id: "drink-" + k, box: P3.item(j), z: 6, key: k, enter: .drop(Double(j) * 0.06), exit: .lift(Double(j) * 0.035),
                                      view: AnyView(StandDrink(type: k, j: j, waving: c.i == nil && live) { hut.pickDrink(j) })))
                }
                out.append(P3Item(id: "tag-drink-\(j)", box: P3.tag(j), z: 7, enter: .flip(Double(j) * 0.05), exit: .flip,
                                  view: AnyView(HangTag(j: j, waving: c.i == nil && live) { Text(name) })))
            }
            if let i = c.i {
                let k = DK.order[i]
                out.append(P3Item(id: "mat-" + k, box: P3.mat, z: 9, key: k, enter: .fade, exit: .fade,
                                  view: AnyView(MatDrinkP3(type: k, press: live ? hut.press : nil) { hut.putBack() })))
            }
        case .cup:
            out.append(chip("Drinks", to: .pick))
            out += stands()
            var hopIndex = 0
            for (j, cup) in type.cups.enumerated() {
                if cup.key != c.cup {
                    out.append(P3Item(id: "glass-" + cup.key, box: P3.item(j), z: 6, key: cup.key, enter: .drop(Double(j) * 0.08), exit: .lift(Double(j) * 0.035),
                                      view: AnyView(StandGlass(look: CafeDrinkLook(dk: c.type, cup: cup.key), label: glassLabel(cup),
                                                               hop: live ? hut.hop : nil, hopIndex: hopIndex) { hut.pickGlass(cup.key) })))
                    hopIndex += 1
                }
                let owned = false        // a glass is paid for with every drink (Shannon, 19 Nov)
                out.append(P3Item(id: "tag-cup-\(j)", box: P3.tag(j), z: 7, enter: .flip(Double(j) * 0.05), exit: .sink,
                                  view: AnyView(HangTag(j: j, waving: false) { PriceText(price: cup.price, owned: owned) })))
            }
            if let cup = c.cup { out.append(work(c, cup: cup, live: live)) }
        case .mix:
            out.append(chip("Cup", to: .cup))
            if let cup = c.cup { out.append(work(c, cup: cup, live: live)) }
            out.append(P3Item(id: "rows-mix", box: P3.rows, z: 8, chrome: true, enter: .none, exit: .sink,
                              view: AnyView(IngredientRows(type: type, adds: c.adds, leaving: hut.leaving, arrive: hut.rowsAt, now: now,
                                                           draggedAt: $draggedAt) { k, frame in hut.toggle(k, from: frame) })))
        case .touch:
            if let cup = c.cup { out.append(work(c, cup: cup, live: live)) }
            out.append(P3Item(id: "rows-touch", box: P3.rows, z: 8, chrome: true, enter: .none, exit: .sink,
                              view: AnyView(TouchRow(type: type, touch: c.touch, arrive: hut.rowsAt, now: now) { hut.setTouch($0) })))
        }
        if ghost { return out.map { var g = $0; g.key = nil; return g } }
        return out
    }

    private func stands() -> [P3Item] {
        (0..<4).map { j in
            P3Item(id: "stand-\(j)", box: P3.stand(j), z: 5, enter: .drop(Double(j) * 0.04), exit: .sink,
                   view: AnyView(CafeImage(name: "cf_dk_p3_stand").allowsHitTesting(false)))
        }
    }

    private func glassLabel(_ cup: DKCup) -> String {
        cup.price == 0 ? "\(cup.name), free" : "\(cup.name), \(cup.price) coins"
    }

    private func chip(_ title: String, to step: CafeHutModel.Step) -> P3Item {
        P3Item(id: "chip-" + title, box: CGRect(x: 14, y: 104, width: 120, height: 30), z: 12, chrome: true, enter: .fade, exit: .fade,
               view: AnyView(
                   Button { Sound.play("ui_back"); hut.goTo(step) } label: {
                       Text("‹ \(title)")
                           .font(CF.font(13)).foregroundStyle(CF.ink)
                           .padding(.horizontal, 12).padding(.top, 5).padding(.bottom, 6)
                           .background(RoundedRectangle(cornerRadius: 14).fill(CF.cream).cafeDrop(2, CF.line.opacity(0.2)))
                           .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(CF.line, lineWidth: 2))
                           .fixedSize()
                   }
                   .buttonStyle(PressStyle())
                   .frame(width: 120, height: 30, alignment: .topLeading)
                   .accessibilityLabel("‹ \(title)")))
    }

    /// The glass on the mat: it stays put from the glass step to serving.
    private func work(_ c: CafeHutModel.Counter, cup: String, live: Bool) -> P3Item {
        let look = CafeDrinkLook(dk: c.type, cup: cup, adds: c.step == .cup ? [] : c.adds, touch: c.step == .touch ? c.touch : nil)
        let w = P3.workBox(c.step)
        return P3Item(id: "work", box: w, z: 9, key: c.step == .cup ? cup : nil, isWork: true, enter: .fade, exit: .fade,
                      view: AnyView(CafeDrinkView(look: look, width: w.width, height: w.height,
                                                  just: live ? hut.just : nil, prev: live ? hut.prev : nil, leaving: live ? hut.leaving : nil).equatable()))
    }

    // MARK: The big button, the coins, an icon hopping into the glass

    private func mainButton(_ c: CafeHutModel.Counter, now: Date, goT: Double?) -> some View {
        var title = "", on = true, serve = false
        switch c.step {
        case .pick: title = c.i == nil ? "" : "Make this!"
        case .cup: title = "Choose"; on = c.cup != nil
        case .mix:
            on = DK.ready(c.type, c.adds)
            title = on ? "Make it" : c.adds.isEmpty ? "Add something first" : "It needs \(hut.type.need)"
        case .touch: title = "Serve drink"; serve = true
        }
        var scale = 1.0, op = 1.0, n = hut.total
        if let b = hut.buttonPop, c.step == .pick {
            let v = Keys([(0, [0.7, 0]), (0.7, [1.04, 1]), (1, [1, 1])]).at(Ease.easeOut(phase(now.timeIntervalSince(b), 0.34)))
            scale = v[0]; op = v[1]
        }
        if let t = goT { op = t < Self.land ? 0.25 : 0.25 + 0.75 * phase(t, 0.3, delay: Self.land) }
        if let pay = hut.pay {
            let t = now.timeIntervalSince(pay.start)
            scale = Keys([(0, [1]), (0.5, [0.95]), (1, [1])]).at(Ease.easeOut(phase(t, 0.24)))[0]
            n = Int(DK.jsRound(Double(pay.n) * (1 - phase(t, pay.length))))
        }
        let r = CafeHutModel.mainButton
        return Group {
            if !title.isEmpty {
                CafeHutButton(title: title, on: on, coins: serve ? n : nil, ring: hut.pay != nil) { hut.main() }
                    .scaleEffect(scale)
                    .opacity(op)
            }
        }
        .frame(width: r.width, height: r.height)
        .position(x: r.midX, y: r.midY)
    }

    private func coins(_ pay: CafeHutModel.Pay, now: Date) -> some View {
        let t = now.timeIntervalSince(pay.start)
        return ZStack(alignment: .topLeading) {
            ForEach(0..<pay.coins, id: \.self) { i in
                let dx = pay.to.x - pay.from.x + Double(i % 3 - 1) * 10, dy = pay.to.y - pay.from.y
                let x = phase(t, 0.6, delay: Double(i) * 0.06)
                let v = Keys([(0, [0, 0, 0.6, 0]), (0.15, [0, -14, 1.1, 1]), (0.55, [dx * 0.5, dy * 0.6 - 60, 1, 1]), (1, [dx, dy, 0.45, 0])])
                    .at(Ease(0.4, 0, 0.6, 1)(x))
                GoldCoin()
                    .frame(width: 22, height: 22)
                    .scaleEffect(v[2])
                    .opacity(v[3])
                    .position(x: pay.from.x + v[0], y: pay.from.y + v[1])
            }
        }
        .frame(width: 375, height: 812, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    /// The ingredient's icon arcs from its saucer to the glass's mouth (0.42 s), as the drink takes it in.
    private func flyIcon(_ f: CafeHutModel.FlyIcon, now: Date) -> some View {
        let t = now.timeIntervalSince(f.start)
        let p = Ease(0.33, 0.1, 0.25, 1)(phase(t, 0.42))
        let g = CafeDrinkView.glassBox(hut.workLook, width: CafeHutModel.work.width, height: CafeHutModel.work.height)
        let to = CGPoint(x: CafeHutModel.work.minX + g.midX, y: CafeHutModel.work.minY + g.minY + 6)
        let from = CGPoint(x: f.from.midX, y: f.from.midY)
        let x = from.x + (to.x - from.x) * p
        let y = from.y + (to.y - from.y) * p - 60 * sin(.pi * p)
        let ic = DK.icon(f.k)
        return Group {
            if let ic {
                CafeImage(name: ic.name).aspectRatio(CGFloat(ic.w / ic.h), contentMode: .fit)
                    .frame(width: 34, height: 34)
                    .scaleEffect(1 - 0.35 * p)
                    .opacity(p < 0.8 ? 1 : 1 - (p - 0.8) / 0.2)
                    .position(x: x, y: y)
            }
        }
        .frame(width: 375, height: 812, alignment: .topLeading)
        .allowsHitTesting(false)
    }
}

// MARK: - The chalkboard

/// White chalk on the board: rubbed out and written again from the left when it changes.
private struct ChalkWriting: View {
    let title: String
    let sub: String?
    let cup: Bool

    var body: some View {
        ZStack {
            VStack(spacing: 3) {
                Text(title)
                    .font(.custom("Chalkduster", size: 18))
                    .foregroundStyle(Color(hex: "#F6F2E6"))
                    .multilineTextAlignment(.center)
                    .lineSpacing(-2)
                    .minimumScaleFactor(0.7)
                if let sub {
                    Text(sub)
                        .font(.custom("Chalkduster", size: 10))
                        .foregroundStyle(Color(hex: "#F3D27A"))
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.7)
                }
                if cup { ChalkCup().frame(width: 74, height: 28) }
            }
            .id(title + (sub ?? ""))
            .transition(.asymmetric(insertion: .modifier(active: ChalkReveal(p: 0), identity: ChalkReveal(p: 1)),
                                    removal: .opacity.animation(.easeIn(duration: 0.18))))
        }
        .animation(.timingCurve(0.3, 0.1, 0.4, 1, duration: 0.5).delay(0.16), value: title + (sub ?? ""))
    }
}

/// Chalk being written: shown from the left up to `p` of its width.
private struct ChalkReveal: ViewModifier, Animatable {
    var p: Double
    var animatableData: Double {
        get { p }
        set { p = newValue }
    }
    func body(content: Content) -> some View {
        content.mask(alignment: .leading) {
            GeometryReader { g in Rectangle().frame(width: g.size.width * p) }
        }
    }
}

/// A cup in white chalk with steam, two yellow dashes on each side (the reference's "Tap a drink").
private struct ChalkCup: View {
    var body: some View {
        Canvas { ctx, size in
            ctx.scaleBy(x: size.width / 74, y: size.height / 28)
            var cup = Path()
            cup.move(to: CGPoint(x: 26, y: 7)); cup.addLine(to: CGPoint(x: 44, y: 7)); cup.addLine(to: CGPoint(x: 42, y: 22))
            cup.addQuadCurve(to: CGPoint(x: 38.7, y: 25), control: CGPoint(x: 41.7, y: 25))
            cup.addLine(to: CGPoint(x: 31.3, y: 25))
            cup.addQuadCurve(to: CGPoint(x: 28, y: 22), control: CGPoint(x: 28.3, y: 25))
            cup.closeSubpath()
            var handle = Path()
            handle.move(to: CGPoint(x: 44, y: 10.5))
            handle.addCurve(to: CGPoint(x: 44.6, y: 17), control1: CGPoint(x: 49, y: 9.5), control2: CGPoint(x: 50.5, y: 17))
            let white = GraphicsContext.Shading.color(Color(hex: "#F6F2E6")), yellow = GraphicsContext.Shading.color(Color(hex: "#F3D27A"))
            ctx.stroke(cup, with: white, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            ctx.stroke(handle, with: white, style: StrokeStyle(lineWidth: 2, lineCap: .round))
            var steam = Path()
            steam.move(to: CGPoint(x: 31, y: 3.5)); steam.addQuadCurve(to: CGPoint(x: 31, y: 6.5), control: CGPoint(x: 29.5, y: 5))
            steam.move(to: CGPoint(x: 36, y: 2.5)); steam.addQuadCurve(to: CGPoint(x: 36, y: 5.5), control: CGPoint(x: 34.5, y: 4))
            ctx.stroke(steam, with: yellow, style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
            var dashes = Path()
            for (a, b) in [((8.0, 9.0), (17.0, 12.0)), ((7.0, 18.0), (17.0, 16.0)), ((66.0, 9.0), (57.0, 12.0)), ((67.0, 18.0), (57.0, 16.0))] {
                dashes.move(to: CGPoint(x: a.0, y: a.1)); dashes.addLine(to: CGPoint(x: b.0, y: b.1))
            }
            ctx.stroke(dashes, with: yellow, style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
        }
        .accessibilityHidden(true)
    }
}

// MARK: - On the stands

/// A drink on its stand (84 x 110): its demo, hopping in turn while nothing is picked.
private struct StandDrink: View {
    let type: String
    let j: Int
    let waving: Bool
    let action: () -> Void
    var body: some View {
        let look = DK.types[type]!.demo
        CafeLoop(paused: !waving) { clock in
            let p = StandHop.phase(clock, j)
            let y = waving ? Keys([(0, [0]), (0.06, [-9]), (0.14, [0]), (1, [0])]).css(p, .easeInOut)[0] : 0
            CafeDrinkView(look: look, width: 84, height: 110).equatable().offset(y: y)
        }
        .frame(width: 84, height: 110)
        .contentShape(Rectangle())
        .onTapGesture(perform: action)
        .accessibilityElement()
        .accessibilityLabel(DK.types[type]?.n ?? type)
        .accessibilityAddTraits(.isButton)
    }
}

/// The stands' hop: one after another, every 3.4 s.
private enum StandHop {
    static func phase(_ clock: Double, _ j: Int) -> Double {
        let t = clock - Double(j) * 0.16
        return (t.truncatingRemainder(dividingBy: 3.4) + 3.4).truncatingRemainder(dividingBy: 3.4) / 3.4
    }
}

/// A paper tag hanging from a stand's peg (60 x 77), swinging a little after its drink hops.
private struct HangTag<Label: View>: View {
    let j: Int
    let waving: Bool
    @ViewBuilder let label: () -> Label
    var body: some View {
        CafeLoop(paused: !waving) { clock in
            let s = StandHop.phase(clock, j) * 3.4 - 0.12
            let swing = waving && s > 0 && s < 1 ? 7 * sin(s * 2 * .pi * 1.6) * (1 - s) : 0
            ZStack {
                CafeImage(name: "cf_dk_p3_tag")
                label()
                    .font(.custom("Noteworthy-Bold", size: 12.5))
                    .foregroundStyle(Color(hex: "#4A3020"))
                    .multilineTextAlignment(.center)
                    .lineSpacing(-3)
                    .minimumScaleFactor(0.75)
                    .frame(width: 44, height: 38)
                    .rotationEffect(.degrees(-6))
                    .offset(x: -2, y: 13)
            }
            .rotationEffect(.degrees(swing), anchor: UnitPoint(x: 0.58, y: 0.04))
        }
        .frame(width: 60, height: 77)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A glass's price on its tag: Free, Yours, or the coins.
private struct PriceText: View {
    let price: Int
    let owned: Bool
    var body: some View {
        HStack(spacing: 2) {
            if price == 0 { Text("Free") } else if owned { Text("Yours") } else {
                GoldCoin().frame(width: 12, height: 12)
                Text("\(price)")
            }
        }
    }
}

/// An empty glass on its stand; it hops when "Choose" is tapped with nothing chosen.
private struct StandGlass: View {
    let look: CafeDrinkLook
    let label: String
    let hop: Date?
    let hopIndex: Int
    let action: () -> Void
    var body: some View {
        CafeClock(start: hop, length: 0.32 + Double(hopIndex) * 0.06 + 0.05) { t in
            let x = t.isFinite ? phase(t, 0.32, delay: Double(hopIndex) * 0.06) : 1
            let y = Keys([(0, [0]), (0.5, [-10]), (1, [0])]).at(Ease.easeOut(x))[0]
            CafeDrinkView(look: look, width: 84, height: 110).equatable().offset(y: y)
        }
        .frame(width: 84, height: 110)
        .contentShape(Rectangle())
        .onTapGesture(perform: action)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityAddTraits(.isButton)
    }
}

/// The picked drink on the mat with a soft glow behind it; tap it to put it back.
private struct MatDrinkP3: View {
    let type: String
    let press: Date?
    let action: () -> Void
    var body: some View {
        let look = DK.types[type]!.demo
        ZStack {
            RadialGradient(colors: [Color(red: 1, green: 240 / 255, blue: 180 / 255).opacity(0.8), Color(red: 1, green: 226 / 255, blue: 140 / 255).opacity(0)],
                           center: .center, startRadius: 0, endRadius: 64)
                .frame(width: 140, height: 140)
                .offset(y: -6)
                .allowsHitTesting(false)
            CafeClock(start: press, length: 0.4) { t in
                let v = t.isFinite ? Keys([(0, [0, 1]), (0.5, [-12, 1.08]), (1, [0, 1])]).at(Ease(0.3, 1.4, 0.5, 1)(phase(t, 0.38))) : [0, 1]
                CafeDrinkView(look: look, width: 98, height: 130).equatable()
                    .scaleEffect(v[1], anchor: .bottom)
                    .offset(y: v[0])
            }
        }
        .frame(width: 98, height: 130)
        .contentShape(Rectangle())
        .onTapGesture(perform: action)
        .accessibilityElement()
        .accessibilityLabel("\(DK.types[type]?.n ?? type) on the mat")
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - The ingredients on the counter

/// The drink's own shop on saucers along the counter: two rows you swipe, filled column by column (so the bases come
/// first). They land column by column; then the rows nudge sideways and "Swipe for more" shows for a moment.
private struct IngredientRows: View {
    let type: DKType
    let adds: [String]
    let leaving: String?
    let arrive: Date?
    let now: Date
    @Binding var draggedAt: Date?
    let tap: (String, CGRect) -> Void

    var body: some View {
        let t = arrive.map { now.timeIntervalSince($0) } ?? 10
        let hinted = draggedAt.map { d in arrive.map { d > $0 } ?? true } ?? false
        let nudge = hinted ? 0 : -40 * (bump(t, 0.85, 0.6) + bump(t, 1.55, 0.6))
        let chip = hinted ? 0 : min(phase(t, 0.2, delay: 0.75), 1 - phase(t, 0.3, delay: 2.7))
        ZStack(alignment: .topLeading) {
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHGrid(rows: [GridItem(.fixed(102), spacing: 0), GridItem(.fixed(102), spacing: 0)], spacing: 0) {
                    ForEach(Array(type.shop.enumerated()), id: \.element) { j, k in
                        IngredientCell(k: k, on: adds.contains(k) && leaving != k, landing: phase(t, 0.4, delay: Double(j / 2) * 0.04), tap: tap)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.top, 4)
                .padding(.bottom, 2)
                .offset(x: nudge)
            }
            .simultaneousGesture(DragGesture(minimumDistance: 6).onChanged { _ in if draggedAt.map({ now.timeIntervalSince($0) > 1 }) ?? true { draggedAt = Date() } })
            .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.9), .init(color: .clear, location: 1)],
                                 startPoint: .leading, endPoint: .trailing))
            SwipeChip()
                .opacity(chip)
                .offset(y: 8 * (1 - chip))
                .position(x: 375 - 14 - 66, y: 4 + 204 + 2 + 16)
                .allowsHitTesting(false)
        }
        .frame(width: P3.rows.width, height: P3.rows.height, alignment: .topLeading)
    }

    /// 0 → 1 → 0 over `length` seconds from `start` (one nudge).
    private func bump(_ t: Double, _ start: Double, _ length: Double) -> Double {
        let x = phase(t, length, delay: start)
        return x <= 0 || x >= 1 ? 0 : sin(.pi * x) * sin(.pi * x)
    }
}

/// One ingredient (82 x 98): its icon on a saucer, a kraft label with its name, the price on the label's corner. In
/// the drink: the saucer glows, the label turns green, a tick.
private struct IngredientCell: View {
    let k: String
    let on: Bool
    let landing: Double
    let tap: (String, CGRect) -> Void

    static let size = CGSize(width: 82, height: 98)

    var body: some View {
        let d = DK.ing(k)
        let p = Ease(0.3, 1.35, 0.5, 1)(landing)
        GeometryReader { g in
            Button { tap(k, CGRect(x: g.frame(in: .named("hutP3")).minX + 17, y: g.frame(in: .named("hutP3")).minY, width: 48, height: 48)) } label: {
                ZStack(alignment: .topLeading) {
                    CafeImage(name: "cf_dk_p3_saucer")
                        .frame(width: 62, height: 37)
                        .shadow(color: Color(hex: "#FFD25A").opacity(on ? 0.95 : 0), radius: 7)
                        .offset(x: 10, y: 31)
                    if let ic = DK.icon(k) {
                        CafeImage(name: ic.name).aspectRatio(CGFloat(ic.w / ic.h), contentMode: .fit)
                            .frame(width: 48, height: 48)
                            .offset(x: 17, y: 0)
                    }
                    Text(d.cardName)
                        .font(CF.font(11, .heavy))
                        .foregroundStyle(Color(hex: on ? "#2F4A22" : "#4A3020"))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                        .lineSpacing(-1)
                        .padding(.horizontal, 3)
                        .frame(width: 78, height: 33)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Color(hex: on ? "#E3F0D5" : "#F7E7C6")).cafeDrop(2, CF.line.opacity(0.2)))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color(hex: on ? "#6F9A52" : "#A0703F"), lineWidth: 1.5))
                        .offset(x: 2, y: 64)
                    HStack(spacing: 1) {
                        GoldCoin().frame(width: 12, height: 12)
                        Text("\(d.p)").font(CF.font(11.5))
                    }
                    .foregroundStyle(Color(hex: "#4A3020"))
                    .padding(.leading, 2).padding(.trailing, 5)
                    .frame(height: 18)
                    .background(Capsule().fill(Color(hex: "#FFF8EC")))
                    .overlay(Capsule().strokeBorder(Color(hex: "#A0703F"), lineWidth: 1.5))
                    .fixedSize()
                    .frame(width: 86, height: 18, alignment: .trailing)
                    .offset(x: 0, y: 55)
                    if on { Tick(size: 20).offset(x: 2, y: 24).transition(.scale.combined(with: .opacity)) }
                }
                .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .frame(width: Self.size.width, height: 102, alignment: .top)
        .offset(y: -26 * (1 - p))
        .opacity(min(1, landing * 1.8))
        .accessibilityElement()
        .accessibilityLabel("\(d.n), \(d.p) coins\(on ? ", in" : "")")
        .accessibilityAddTraits(.isButton)
    }
}

/// "Swipe for more", with a hand and an arrow.
private struct SwipeChip: View {
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "hand.point.up.left.fill").font(.system(size: 13)).foregroundStyle(CF.soft)
            Text("Swipe for more").font(CF.font(13)).foregroundStyle(CF.ink)
            Image(systemName: "arrow.right").font(.system(size: 11, weight: .heavy)).foregroundStyle(Color(hex: "#C9783E"))
        }
        .padding(.horizontal, 11).frame(height: 28)
        .background(Capsule().fill(CF.cream).cafeDrop(3, CF.line.opacity(0.25)))
        .overlay(Capsule().strokeBorder(CF.line, lineWidth: 2))
        .fixedSize()
        .frame(width: 132, height: 28)
    }
}

/// "Make it yours": None and the four straws (or ribbons), on saucers along the counter.
private struct TouchRow: View {
    let type: DKType
    let touch: String?
    let arrive: Date?
    let now: Date
    let pick: (String?) -> Void

    var body: some View {
        let t = arrive.map { now.timeIntervalSince($0) } ?? 10
        let opts: [String?] = [nil] + (type.straw ? DK.strawOrder : DK.bowOrder)
        HStack(spacing: 0) {
            ForEach(Array(opts.enumerated()), id: \.offset) { j, o in
                cell(o, landing: phase(t, 0.4, delay: Double(j) * 0.05))
            }
        }
        .frame(width: P3.rows.width, height: P3.rows.height, alignment: .top)
        .padding(.top, 22)
        .frame(width: P3.rows.width, height: P3.rows.height, alignment: .topLeading)
    }

    private func cell(_ o: String?, landing: Double) -> some View {
        let on = touch == o
        let p = Ease(0.3, 1.35, 0.5, 1)(landing)
        let label = o.map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? "None"
        return Button { pick(o) } label: {
            ZStack(alignment: .topLeading) {
                CafeImage(name: "cf_dk_p3_saucer")
                    .frame(width: 52, height: 31)
                    .shadow(color: Color(hex: "#FFD25A").opacity(on ? 0.95 : 0), radius: 6)
                    .offset(x: 9, y: 34)
                Group {
                    if let o {
                        if type.straw {
                            CafeStraw(colour: o).frame(width: type.key == "boba" ? 14 : 10, height: 46).rotationEffect(.degrees(14))
                        } else if let bow = DK.pcs["bow_" + o] {
                            CafeImage(name: bow.name).aspectRatio(CGFloat(bow.w / bow.h), contentMode: .fit).frame(width: 40, height: 34)
                        }
                    }
                }
                .frame(width: 70, height: 50)
                Text(label)
                    .font(CF.font(10.5, .heavy))
                    .foregroundStyle(Color(hex: on ? "#2F4A22" : "#4A3020"))
                    .frame(width: 62, height: 24)
                    .background(RoundedRectangle(cornerRadius: 7).fill(Color(hex: on ? "#E3F0D5" : "#F7E7C6")).cafeDrop(2, CF.line.opacity(0.2)))
                    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Color(hex: on ? "#6F9A52" : "#A0703F"), lineWidth: 1.5))
                    .offset(x: 4, y: 64)
                if on { Tick(size: 17).offset(x: 2, y: 28) }
            }
            .frame(width: 70, height: 90, alignment: .topLeading)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .offset(y: -26 * (1 - p))
        .opacity(min(1, landing * 1.8))
        .frame(width: 70, height: 90)
        .accessibilityLabel(o == nil ? "None" : "\(label) \(type.straw ? "straw" : "ribbon")")
    }
}
