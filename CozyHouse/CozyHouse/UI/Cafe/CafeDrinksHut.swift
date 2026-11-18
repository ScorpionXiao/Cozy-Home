import SwiftUI

/// One thing on the hut's counter: its box (phone px), paint order, and how it moves between steps.
private struct HutItem: Identifiable {
    let id: String
    let box: CGRect
    let z: Double
    var rise = false            // the shelf, its glasses, tags, coaster and panels come up from 110 px lower
    var key: String? = nil      // glides when it moves (dkFlip)
    var anchor: Alignment = .center
    var isWork = false          // the glass on the mat
    var chrome = false          // the back chip and panels (hidden under the serving tray)
    let view: AnyView
}

/// The drinks hut (the sim's dkScreen): the kitchen, you behind the counter, and the step you're on.
struct CafeDrinksHut: View {
    @ObservedObject var hut: CafeHutModel
    @EnvironmentObject var store: HouseStore
    var character: String?

    var body: some View {
        TimelineView(.animation(paused: !running(Date()))) { _ in
            screen(Date())
        }
        .frame(width: 375, height: 812, alignment: .topLeading)
    }

    private func running(_ now: Date) -> Bool {
        if let g = hut.go, now.timeIntervalSince(g.start) < CafeHutModel.T + 0.1 { return true }
        if let f = hut.flip, now.timeIntervalSince(f.start) < f.duration { return true }
        if hut.pay != nil || hut.press != nil { return true }
        if let h = hut.hop, now.timeIntervalSince(h) < 0.55 { return true }
        if let b = hut.buttonPop, now.timeIntervalSince(b) < 0.4 { return true }
        return false
    }

    // MARK: The screen

    private func screen(_ now: Date) -> some View {
        let c = hut.counter
        let goT = hut.go.map { now.timeIntervalSince($0.start) }
        let goP = goT.map { Ease.zoom(phase($0, CafeHutModel.T)) }
        let oy0 = hut.go.map { CafeHutModel.oy($0.from.step) } ?? CafeHutModel.oy(c.step)
        let oy1 = CafeHutModel.oy(c.step)
        let oy = oy0 + (oy1 - oy0) * (goP ?? 1)
        let items = self.items(c, ghost: false)
        let ghost = hut.go.flatMap { g -> [HutItem]? in
            guard let t = goT, t < CafeHutModel.T * 0.75 else { return nil }
            return self.items(g.from, ghost: true).filter { !(g.keepWork && $0.isWork) }
        }
        let dy = oy1 - oy0
        let serving = hut.serve != nil

        return ZStack(alignment: .topLeading) {
            kitchen(oy).zIndex(0)
            me(c, goP: goP).zIndex(4)
            ForEach(Array(items.enumerated()), id: \.element.id) { _, it in
                placed(it, order: order(of: it, in: items), now: now, goT: goT, dy: dy, serving: serving)
                    .zIndex(it.z)
            }
            front(oy).zIndex(8)
            if let ghost, let t = goT {
                let p = Ease.zoom(phase(t, CafeHutModel.T * 0.75))
                ZStack(alignment: .topLeading) {
                    ForEach(ghost) { it in
                        it.view.frame(width: it.box.width, height: it.box.height, alignment: it.anchor)
                            .position(x: it.box.midX, y: it.box.midY)
                            .zIndex(it.z)
                    }
                }
                .frame(width: 375, height: 812, alignment: .topLeading)
                .offset(y: (dy == 0 ? 30 : dy) * p)
                .opacity(1 - p)
                .allowsHitTesting(false)
                .zIndex(9.5)
            }
            ForEach(hut.sparks) { s in CafeSpark(at: s.at, delay: s.delay) }.zIndex(13)
            mainButton(c, now: now, goT: goT)
                .opacity(serving ? 0 : 1)
                .allowsHitTesting(!serving)
                .zIndex(15)
            if let pay = hut.pay { coins(pay, now: now).zIndex(40) }
        }
        .frame(width: 375, height: 812, alignment: .topLeading)
    }

    /// The stagger order among the things that come in (the kept glass doesn't).
    private func order(of it: HutItem, in items: [HutItem]) -> Int {
        let list = items.filter { !($0.isWork && hut.go?.keepWork == true) }
        return list.firstIndex { $0.id == it.id } ?? 0
    }

    /// A thing in its box, coming in (dkGo), gliding (dkFlip) or hidden under the serving tray.
    private func placed(_ it: HutItem, order n: Int, now: Date, goT: Double?, dy: Double, serving: Bool) -> some View {
        var off = CGSize.zero, op = 1.0, sc = 1.0
        if let t = goT, !(it.isWork && hut.go?.keepWork == true) {
            let p = Ease.zoom(phase(t, CafeHutModel.T, delay: Double(min(n, 8)) * 0.022))
            off.height = (-dy + (it.rise ? 110 : 0)) * (1 - p)
            op = p
        }
        if let k = it.key, let f = hut.flip, let m = f.moves[k] {
            let p = Ease(0.4, 0.1, 0.3, 1)(phase(now.timeIntervalSince(f.start), f.duration))
            let v = Keys([(0, [m.dx, m.dy, m.sc]), (0.45, [m.dx * 0.4, m.dy * 0.4 - 30, (m.sc + 1) / 2]), (1, [0, 0, 1])]).at(p)
            off.width += v[0]; off.height += v[1]; sc = v[2]
        }
        let hidden = serving && (it.chrome || it.isWork)
        return it.view
            .frame(width: it.box.width, height: it.box.height, alignment: it.anchor)
            .scaleEffect(sc, anchor: .bottom)
            .offset(off)
            .opacity(hidden ? 0 : op)
            .allowsHitTesting(!hidden)
            .position(x: it.box.midX, y: it.box.midY)
    }

    // MARK: The stage: kitchen, you, the counter's front edge

    private func kitchen(_ oy: Double) -> some View {
        CafeImage(name: CafeData.shared.background("kitchen2"))
            .frame(width: 375, height: 941.5)
            .offset(y: oy - CafeHutModel.DY)
            .frame(width: 375, height: 812, alignment: .topLeading)
            .clipped()
            .allowsHitTesting(false)
    }

    /// The same picture again over your legs, below the counter's back edge.
    private func front(_ oy: Double) -> some View {
        kitchen(oy)
            .mask(alignment: .topLeading) {
                Rectangle().frame(width: 375, height: max(0, 812 - (399.5 + oy))).offset(y: 399.5 + oy)
            }
            .allowsHitTesting(false)
    }

    private func me(_ c: CafeHutModel.Counter, goP: Double?) -> some View {
        func spot(_ s: CafeHutModel.Step) -> CGPoint { s == .pick ? CGPoint(x: 187.5, y: 242) : CGPoint(x: 112, y: 204) }
        let a = hut.go.map { spot($0.from.step) } ?? spot(c.step), b = spot(c.step), p = goP ?? 1
        let picture = character.flatMap { Characters.named($0)?.picture(.front) } ?? "cf_spr_c2_you"
        let aspect = UIImage(named: picture).map { $0.size.width / max($0.size.height, 1) } ?? 0.73
        let h: CGFloat = 202, w = h * aspect
        return CafeImage(name: picture)
            .frame(width: w, height: h)
            .position(x: a.x + (b.x - a.x) * p, y: a.y + (b.y - a.y) * p + h / 2)
            .allowsHitTesting(false)
    }

    // MARK: Each step's things

    private func items(_ c: CafeHutModel.Counter, ghost: Bool) -> [HutItem] {
        let g = ghost ? "ghost-" : ""
        var out: [HutItem] = []
        let type = DK.types[c.type] ?? DK.types["tea"]!
        switch c.step {
        case .pick:
            if let tray = CafeData.shared.sized("dk", "f", "tray") {
                out.append(HutItem(id: g + "tray", box: CGRect(x: 17.5, y: 322 + CafeHutModel.DY, width: 340, height: 340 * tray.aspect), z: 6,
                                   view: AnyView(CafeImage(name: tray.name).allowsHitTesting(false))))
            }
            for (j, x) in DK.order.enumerated() where j != c.i {
                out.append(HutItem(id: g + "sm-" + x, box: CafeHutModel.samplerBox(j), z: 7, key: x,
                                   view: AnyView(SamplerDrink(type: x, j: j, waving: c.i == nil) { hut.pickDrink(j) })))
            }
            if let i = c.i {
                let k = DK.order[i]
                out.append(HutItem(id: g + "big-" + k, box: CafeHutModel.matBox(i), z: 9, key: k,
                                   view: AnyView(MatDrink(type: k, press: ghost ? nil : hut.press) { hut.putBack() })))
                out.append(HutItem(id: g + "name", box: CGRect(x: max(95, min(280, CafeHutModel.bx(i))) - 150, y: 452 + CafeHutModel.DY, width: 300, height: 60),
                                   z: 10, anchor: .top, view: AnyView(Plaque(text: DK.types[k]?.n ?? k))))
            } else {
                out.append(HutItem(id: g + "hint-pick", box: CGRect(x: 37.5, y: 528, width: 300, height: 60), z: 10, anchor: .top,
                                   view: AnyView(Plaque(text: "Choose a drink to make", hint: true))))
            }
        case .cup:
            out.append(chip("Drinks", to: .pick, g))
            if let cup = c.cup {
                out.append(work(c, cup: cup, g))
            } else {
                out.append(HutItem(id: g + "hint-cup", box: CGRect(x: 37.5, y: 416, width: 300, height: 60), z: 10, anchor: .top,
                                   view: AnyView(Plaque(text: "Pick a glass from the shelf", hint: true))))
            }
            if let shelf = CafeData.shared.sized("dk", "f", "shelf") {
                out.append(HutItem(id: g + "shelf", box: CGRect(x: 12, y: 446, width: 351, height: 351 * shelf.aspect), z: 9, rise: true,
                                   view: AnyView(CafeImage(name: shelf.name).allowsHitTesting(false))))
            }
            var hopIndex = 0
            for (j, cup) in type.cups.enumerated() {
                let x = CafeHutModel.shelfXs[j]
                if c.cup == cup.key {
                    out.append(HutItem(id: g + "coaster-" + cup.key, box: CGRect(x: x - 30, y: 543, width: 60, height: 13), z: 10, rise: true,
                                       view: AnyView(Coaster())))
                } else {
                    out.append(HutItem(id: g + "glass-" + cup.key, box: CafeHutModel.shelfBox(j), z: 10, rise: true, key: cup.key,
                                       view: AnyView(ShelfGlass(look: CafeDrinkLook(dk: c.type, cup: cup.key), label: glassLabel(cup),
                                                                hop: ghost ? nil : hut.hop, hopIndex: hopIndex) { hut.pickGlass(cup.key) })))
                    hopIndex += 1
                }
                let owned = cup.price == 0 || store.ownsCafeGlass(cup.key)
                out.append(HutItem(id: g + "tag-" + cup.key, box: CGRect(x: x - 36, y: 584, width: 72, height: 26), z: 11, rise: true, anchor: .top,
                                   view: AnyView(GlassTag(price: cup.price, owned: owned, on: c.cup == cup.key) { hut.pickGlass(cup.key) })))
            }
        case .mix:
            out.append(chip("Cup", to: .cup, g))
            if let cup = c.cup { out.append(work(c, cup: cup, g)) }
            out.append(HutItem(id: g + "panel-mix", box: CGRect(x: 12, y: 442, width: 351, height: 176), z: 10, rise: true, chrome: true,
                               view: AnyView(MixPanel(type: type, adds: c.adds, leaving: hut.leaving) { hut.toggle($0) })))
        case .touch:
            if let cup = c.cup { out.append(work(c, cup: cup, g)) }
            out.append(HutItem(id: g + "panel-touch", box: CGRect(x: 12, y: 446, width: 351, height: 172), z: 10, rise: true, chrome: true,
                               view: AnyView(TouchPanel(type: type, touch: c.touch) { hut.setTouch($0) })))
        }
        if ghost { return out.map { HutItem(id: $0.id, box: $0.box, z: $0.z, rise: $0.rise, key: nil, anchor: $0.anchor, isWork: $0.isWork, chrome: $0.chrome, view: AnyView($0.view.allowsHitTesting(false))) } }
        return out
    }

    private func glassLabel(_ cup: DKCup) -> String {
        cup.price == 0 ? "\(cup.name), free" : store.ownsCafeGlass(cup.key) ? "\(cup.name), yours" : "\(cup.name), \(cup.price) coins"
    }

    private func chip(_ title: String, to step: CafeHutModel.Step, _ g: String) -> HutItem {
        HutItem(id: g + "chip-" + title, box: CGRect(x: 14, y: 104, width: 120, height: 30), z: 12, anchor: .topLeading, chrome: true,
                view: AnyView(
                    Button { Sound.play("ui_back"); hut.goTo(step) } label: {
                        Text("‹ \(title)")
                            .font(CF.font(13)).foregroundStyle(CF.ink)
                            .padding(.horizontal, 12).padding(.top, 5).padding(.bottom, 6)
                            .background(RoundedRectangle(cornerRadius: 14).fill(CF.cream).cafeDrop(2, CF.line.opacity(0.2 / 0.3 * 0.3)))
                            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(CF.line, lineWidth: 2))
                            .fixedSize()
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityLabel("‹ \(title)")))
    }

    /// The glass on the mat (#dkWork): it stays put from the shelf step to serving.
    private func work(_ c: CafeHutModel.Counter, cup: String, _ g: String) -> HutItem {
        let look = CafeDrinkLook(dk: c.type, cup: cup, adds: c.step == .cup ? [] : c.adds, touch: c.step == .touch ? c.touch : nil)
        let live = g.isEmpty
        return HutItem(id: g + "work", box: CafeHutModel.work, z: 9, key: c.step == .cup ? cup : nil, isWork: true,
                       view: AnyView(CafeDrinkView(look: look, width: 170, height: 186,
                                                   just: live ? hut.just : nil, prev: live ? hut.prev : nil, leaving: live ? hut.leaving : nil).equatable()))
    }

    // MARK: The big button

    private func mainButton(_ c: CafeHutModel.Counter, now: Date, goT: Double?) -> some View {
        let total = DK.cost(c.adds)
        var title = "", on = true, serve = false
        switch c.step {
        case .pick: title = c.i == nil ? "" : "Make this!"
        case .cup: title = "Choose"; on = c.cup != nil
        case .mix:
            on = DK.ready(c.type, c.adds)
            title = on ? "Make it" : c.adds.isEmpty ? "Add something first" : "It needs \(hut.type.need)"
        case .touch: title = "Serve drink"; serve = true
        }
        var scale = 1.0, op = 1.0, n = total
        if let b = hut.buttonPop, c.step == .pick {
            let v = Keys([(0, [0.7, 0]), (0.7, [1.04, 1]), (1, [1, 1])]).at(Ease.easeOut(phase(now.timeIntervalSince(b), 0.34)))
            scale = v[0]; op = v[1]
        }
        if let t = goT { op = t < 0.272 ? 0.2 : 0.2 + 0.8 * phase(t, 0.36, delay: 0.272) }
        let pay = hut.pay
        if let pay {
            let t = now.timeIntervalSince(pay.start)
            scale = Keys([(0, [1]), (0.5, [0.95]), (1, [1])]).at(Ease.easeOut(phase(t, 0.24)))[0]
            n = Int(DK.jsRound(Double(pay.n) * (1 - phase(t, pay.length))))
        }
        return Group {
            if !title.isEmpty {
                CafeHutButton(title: title, on: on, coins: serve ? n : nil, ring: pay != nil) { hut.main() }
                    .scaleEffect(scale)
                    .opacity(op)
            }
        }
        .frame(width: 207, height: 54)
        .position(x: CafeHutModel.mainButton.midX, y: CafeHutModel.mainButton.midY)
    }

    /// The coins hopping from the button into the glass (payCoins).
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
}

// MARK: - Pieces of the hut

/// The sim's main button in the hut: a sage capsule (greyed: tan, smaller text), with the price on "Serve drink".
struct CafeHutButton: View {
    let title: String
    var on = true
    var coins: Int? = nil
    var ring = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 0) {
                Text(title)
                if let coins {
                    GoldCoin().frame(width: 22, height: 22).padding(.leading, 5).padding(.trailing, 3)
                    Text("\(coins)").monospacedDigit()
                }
            }
            .font(CF.font(on ? 20 : 16.5))
            .foregroundStyle(on ? Color.white : CF.soft)
            .shadow(color: on ? Color(red: 40 / 255, green: 70 / 255, blue: 25 / 255).opacity(0.4) : .clear, radius: 0, y: 1)
            .multilineTextAlignment(.center)
            .lineSpacing(on ? 0 : 2)
            .padding(.horizontal, on ? 0 : 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                Capsule().fill(on ? CF.sage : Color(hex: "#E4C9A8"))
                    .overlay(Capsule().subtracting(Capsule().offset(y: on ? -4 : -3)).fill(Color.black.opacity(on ? 0.14 : 0.06)))
                    .cafeDrop(on ? 3 : 0, CF.line.opacity(0.3))
            )
            .overlay(Capsule().strokeBorder(CF.line, lineWidth: 2.5))
            .background(Capsule().stroke(Color(red: 1, green: 214 / 255, blue: 110 / 255).opacity(ring ? 0.55 : 0), lineWidth: 10))
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(coins.map { "\(title), \($0) coins" } ?? title)
    }
}

/// A cream plaque with a name ("Bubble tea") or a hint ("Choose a drink to make").
private struct Plaque: View {
    let text: String
    var hint = false
    var body: some View {
        Text(text)
            .font(CF.font(hint ? 15 : 21))
            .foregroundStyle(hint ? Color(hex: "#6B4A2E") : CF.ink)
            .lineLimit(1)
            .padding(.horizontal, hint ? 16 : 20).padding(.top, hint ? 7 : 6).padding(.bottom, hint ? 8 : 7)
            .background(RoundedRectangle(cornerRadius: 18).fill(CF.cream.opacity(hint ? 0.9 : 0.96)).cafeDrop(3, CF.line.opacity(0.25)))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(CF.line, lineWidth: 2.5))
            .fixedSize()
            .allowsHitTesting(false)
    }
}

/// A drink on the sampler tray (76 x 90): its demo, hopping in turn while nothing is picked.
private struct SamplerDrink: View {
    let type: String
    let j: Int
    let waving: Bool
    let action: () -> Void
    var body: some View {
        let look = DK.types[type]!.demo
        CafeLoop(paused: !waving) { clock in
            let delay = Double(j) * 0.16
            let p = ((clock - delay).truncatingRemainder(dividingBy: 3.4) + 3.4).truncatingRemainder(dividingBy: 3.4) / 3.4
            let y = waving ? Keys([(0, [0]), (0.06, [-7]), (0.14, [0]), (1, [0])]).css(p, .easeInOut)[0] : 0
            CafeDrinkView(look: look, width: 76, height: 90).equatable().offset(y: y)
        }
        .frame(width: 76, height: 90)
        .contentShape(Rectangle())
        .onTapGesture(perform: action)
        .accessibilityElement()
        .accessibilityLabel(DK.types[type]?.n ?? type)
        .accessibilityAddTraits(.isButton)
    }
}

/// The picked drink on the mat (96 x 128) with a soft glow behind it; tap it to put it back.
private struct MatDrink: View {
    let type: String
    let press: Date?
    let action: () -> Void
    var body: some View {
        let look = DK.types[type]!.demo
        ZStack(alignment: .topLeading) {
            CafeLoop { clock in
                let p = clock.truncatingRemainder(dividingBy: 2.2) / 2.2
                RadialGradient(colors: [Color(red: 1, green: 240 / 255, blue: 180 / 255).opacity(0.9), Color(red: 1, green: 226 / 255, blue: 140 / 255).opacity(0)],
                               center: .center, startRadius: 0, endRadius: 70)
                    .frame(width: 150, height: 150)
                    .clipShape(Circle())
                    .opacity(1 - 0.5 * (p < 0.5 ? Ease.easeInOut(p / 0.5) : 1 - Ease.easeInOut((p - 0.5) / 0.5)))
            }
            .frame(width: 150, height: 150)
            .position(x: 48, y: 128 * 0.58)
            .allowsHitTesting(false)
            CafeClock(start: press, length: 0.4) { t in
                let v = t.isFinite ? Keys([(0, [0, 1]), (0.5, [-12, 1.08]), (1, [0, 1])]).at(Ease(0.3, 1.4, 0.5, 1)(phase(t, 0.38))) : [0, 1]
                CafeDrinkView(look: look, width: 96, height: 128).equatable()
                    .scaleEffect(v[1], anchor: .bottom)
                    .offset(y: v[0])
            }
        }
        .frame(width: 96, height: 128)
        .contentShape(Rectangle())
        .onTapGesture(perform: action)
        .accessibilityElement()
        .accessibilityLabel("\(DK.types[type]?.n ?? type) on the mat")
        .accessibilityAddTraits(.isButton)
    }
}

/// An empty glass on the shelf (68 x 80); it hops when "Choose" is tapped with nothing chosen.
private struct ShelfGlass: View {
    let look: CafeDrinkLook
    let label: String
    let hop: Date?
    let hopIndex: Int
    let action: () -> Void
    var body: some View {
        CafeClock(start: hop, length: 0.32 + Double(hopIndex) * 0.06 + 0.05) { t in
            let x = t.isFinite ? phase(t, 0.32, delay: Double(hopIndex) * 0.06) : 1
            let y = Keys([(0, [0]), (0.5, [-8]), (1, [0])]).at(Ease.easeOut(x))[0]
            CafeDrinkView(look: look, width: 68, height: 78).equatable()
                .offset(y: 1 + y)
        }
        .frame(width: 68, height: 80, alignment: .topLeading)
        .contentShape(Rectangle())
        .onTapGesture(perform: action)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityAddTraits(.isButton)
    }
}

/// The golden coaster left on the shelf where the chosen glass stood.
private struct Coaster: View {
    var body: some View {
        Ellipse()
            .fill(EllipticalGradient(colors: [Color(hex: "#FFE9A8"), Color(hex: "#E7B04A")], center: UnitPoint(x: 0.5, y: 0.35),
                                     startRadiusFraction: 0, endRadiusFraction: 0.72))
            .overlay(Ellipse().strokeBorder(Color(hex: "#9A6A12"), lineWidth: 2))
            .shadow(color: Color(red: 1, green: 214 / 255, blue: 110 / 255).opacity(0.9), radius: 6)
            .allowsHitTesting(false)
    }
}

/// A glass's price tag on the shelf: Free, Yours, or the coins.
private struct GlassTag: View {
    let price: Int
    let owned: Bool
    let on: Bool
    let action: () -> Void
    var body: some View {
        HStack(spacing: 2) {
            if price == 0 { Text("Free") } else if owned { Text("Yours") } else {
                GoldCoin().frame(width: 13, height: 13)
                Text("\(price)")
            }
        }
        .font(CF.font(12))
        .foregroundStyle(CF.line)
        .padding(.horizontal, 9).padding(.top, 2).padding(.bottom, 3)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(hex: on ? "#FFE08A" : "#FFF4D6")).cafeDrop(2, CF.line.opacity(0.2)))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color(hex: "#C9952E"), lineWidth: 2))
        .fixedSize()
        .contentShape(Rectangle())
        .onTapGesture(perform: action)
        .accessibilityHidden(true)
    }
}

/// A cream panel (the sim's .dkpanel).
private struct HutPanel<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        content()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(RoundedRectangle(cornerRadius: 20).fill(CF.cream.opacity(0.97)).cafeDrop(3, CF.line.opacity(0.25)))
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(CF.line, lineWidth: 2.5))
    }
}

/// "Mix your …": the drink's own shop, two rows that scroll sideways, filled column by column.
private struct MixPanel: View {
    let type: DKType
    let adds: [String]
    let leaving: String?
    let tap: (String) -> Void
    var body: some View {
        HutPanel {
            VStack(spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Mix your \(type.noun)").font(CF.font(16)).foregroundStyle(CF.ink)
                    Spacer(minLength: 4)
                    Text(adds.isEmpty ? "You pay when you serve it" : "Tap again to take it out")
                        .font(CF.font(11.5, .bold)).foregroundStyle(CF.muted)
                }
                .padding(.horizontal, 14)
                .padding(.top, 7)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHGrid(rows: [GridItem(.fixed(62), spacing: 6), GridItem(.fixed(62), spacing: 6)], spacing: 6) {
                        ForEach(type.shop, id: \.self) { k in
                            ShopCard(k: k, on: adds.contains(k) && leaving != k) { tap(k) }
                        }
                    }
                    .padding(.horizontal, 12).padding(.top, 6).padding(.bottom, 4)
                }
                .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.88), .init(color: .clear, location: 1)],
                                     startPoint: .leading, endPoint: .trailing))
                .padding(.top, 2)
                Spacer(minLength: 0)
            }
        }
    }
}

/// One ingredient in the shop: icon, name, price; ticked when it's in.
private struct ShopCard: View {
    let k: String
    let on: Bool
    let tap: () -> Void
    var body: some View {
        let d = DK.ing(k)
        Button(action: tap) {
            VStack(spacing: 0) {
                if let ic = DK.icon(k) {
                    CafeImage(name: ic.name).aspectRatio(CGFloat(ic.w / ic.h), contentMode: .fit).frame(width: 32, height: 24).padding(.top, 1)
                }
                Spacer(minLength: 0)
                Text(d.cardName).font(CF.font(9.5)).foregroundStyle(CF.ink).lineLimit(1).truncationMode(.tail).frame(maxWidth: 64)
                HStack(spacing: 2) {
                    GoldCoin().frame(width: 14, height: 14)
                    Text("\(d.p)").font(CF.font(11))
                }
                .foregroundStyle(Color(hex: "#6B4A2E"))
            }
            .padding(.horizontal, 2).padding(.top, 2).padding(.bottom, 3)
            .frame(width: 70, height: 62)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: on ? "#EEF6E6" : "#FFF8EC")))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color(hex: on ? "#86B06A" : "#E8D3B0"), lineWidth: 2))
            .overlay(alignment: .topTrailing) { if on { Tick(size: 18).offset(x: 5, y: -6) } }
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("\(d.n), \(d.p) coins\(on ? ", in" : "")")
    }
}

/// The green ✓ badge.
struct Tick: View {
    var size: CGFloat = 18
    var body: some View {
        Text("✓")
            .font(.system(size: size * 0.6, weight: .black, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Circle().fill(CF.sage))
            .overlay(Circle().strokeBorder(.white, lineWidth: 2))
    }
}

/// "Make it yours": None, then the four straw / ribbon colours.
private struct TouchPanel: View {
    let type: DKType
    let touch: String?
    let pick: (String?) -> Void
    var body: some View {
        let opts: [String?] = [nil] + (type.straw ? DK.strawOrder : DK.bowOrder)
        HutPanel {
            VStack(spacing: 0) {
                Text("Make it yours").font(CF.font(16)).foregroundStyle(CF.ink)
                HStack(spacing: 7) {
                    ForEach(opts, id: \.self) { o in option(o) }
                }
                .padding(.top, 9)
                Text(type.straw ? (type.key == "boba" ? "Free · a fat bubble tea straw" : "Free · a striped straw") : "Free · a ribbon on the glass")
                    .font(CF.font(13, .semibold)).foregroundStyle(CF.soft)
                    .padding(.top, 6)
            }
            .padding(.horizontal, 10).padding(.top, 9)
        }
    }

    private func option(_ o: String?) -> some View {
        let on = touch == o
        let label = o.map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? "None"
        return Button { pick(o) } label: {
            VStack(spacing: 0) {
                if let o {
                    Spacer(minLength: 0)
                    if type.straw {
                        CafeStraw(colour: o).frame(width: type.key == "boba" ? 18 : 12, height: 52).rotationEffect(.degrees(14))
                    } else if let bow = DK.pcs["bow_" + o] {
                        CafeImage(name: bow.name).aspectRatio(CGFloat(bow.w / bow.h), contentMode: .fit).frame(width: 46, height: 40)
                    }
                    Text(label).font(CF.font(10.5)).foregroundStyle(CF.ink).padding(.top, 4)
                } else {
                    Spacer(minLength: 0)
                    Text("None").font(CF.font(12, .bold)).foregroundStyle(CF.muted)
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, 2).padding(.top, 3).padding(.bottom, 5)
            .frame(maxWidth: .infinity)
            .frame(height: 96)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color(hex: on ? "#FFF1D2" : "#FFF8EC")))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color(hex: on ? "#E0A63A" : "#E8D3B0"), lineWidth: 2))
            .background(RoundedRectangle(cornerRadius: 14).stroke(Color(red: 224 / 255, green: 166 / 255, blue: 58 / 255).opacity(on ? 0.22 : 0), lineWidth: 6))
            .overlay(alignment: .topTrailing) { if on { Tick(size: 20).offset(x: 6, y: -7) } }
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(o == nil ? "None" : "\(label) \(type.straw ? "straw" : "ribbon")")
    }
}
