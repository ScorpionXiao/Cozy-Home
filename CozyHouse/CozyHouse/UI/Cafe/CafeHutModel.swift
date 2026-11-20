import SwiftUI

/// The drinks hut (the sim's `S.dk` and its actions): pick a drink on the sampler tray, its glass from the shelf,
/// mix it from its own little shop, a free straw or ribbon, then pay and serve it.
@MainActor
final class CafeHutModel: ObservableObject {
    enum Step: Equatable { case pick, cup, mix, touch }

    /// What's on the counter (the sim's `S.dk` without its one-shot flags).
    struct Counter: Equatable {
        var step: Step = .pick
        var i: Int? = nil               // the drink on the mat (an index of DK.order), pick step
        var type = "tea"                // the drink being made
        var cup: String? = nil          // its glass
        var adds: [String] = []         // in tap order
        var touch: String? = nil        // straw / ribbon colour
    }

    /// dkGo: the old step fades out (its ghost) while the new one comes in.
    struct Go { let from: Counter; let start: Date; let keepWork: Bool }
    /// dkFlip: keyed things glide from where they were (dx, dy from bottom centre, scale).
    struct Flip { let start: Date; let duration: Double; let moves: [String: (dx: Double, dy: Double, sc: Double)] }
    /// payCoins: coins hop from the button into the glass.
    struct Pay { let start: Date; let n: Int; let coins: Int; let length: Double; let from: CGPoint; let to: CGPoint }
    struct Spark: Identifiable { let id = UUID(); let at: CGPoint; let delay: Double }
    /// The serving tray (the sim's `#reveal`).
    struct Serve {
        let drink: CafeDrink
        let first: Bool                 // a secret recipe made for the first time
        let from: CGRect                // the glass box on the mat (phone px), where it lifts from
        let start: Date
        var flipped = false             // the card shows who it's for
        var who: String? = nil
        var note = ""
        var leaving: Date? = nil        // Take a sip or Give pressed
        var giving = false
        var shakeAt: Date? = nil
        var notePulseAt: Date? = nil
    }

    @Published var counter = Counter()
    @Published var just: String?
    @Published var prev: DKColour?
    @Published var leaving: String?
    @Published var go: Go?
    @Published var flip: Flip?
    @Published var pay: Pay?
    @Published var press: Date?             // "Make this!": the drink on the mat jumps
    @Published var buttonPop: Date?         // the main button pops in
    @Published var hop: Date?               // "Choose" with no glass: the shelf glasses hop
    @Published var sparks: [Spark] = []
    @Published var serve: Serve?
    @Published var closing: Date?           // the serving tray fades away
    /// Taking a sip of the drink you just made (the sip moment over the hut).
    struct Sip: Equatable {
        let drink: CafeDrink
        let start: Date
    }
    @Published var sipping: Sip?
    /// P3: when the ingredient (or touch) row starts landing on the counter, for its drop and the swipe hint.
    @Published var rowsAt: Date?
    /// P3: an ingredient's icon hopping from its saucer into the glass.
    struct FlyIcon: Equatable { let k: String; let from: CGRect; let start: Date }
    @Published var flyIcon: FlyIcon?
    @Published var noteEditing = false
    /// The HUD's coins stay as they were while the drink is served (they update when it closes).
    @Published var shownCoins: Int?

    weak var cafe: CafeModel?
    weak var store: HouseStore?
    private var buttonIn = false

    /// Shannon, 19 Nov: the drinks hut as P3 (drinks and glasses on wooden stands with paper tags, a chalkboard by the
    /// tree, the ingredients on saucers along the counter, the drink made on the mat in front). False: the sampler
    /// tray, the glass shelf and the cream panels (CafeDrinksHut).
    static let p3 = true

    /// How long a step change takes: P3 clears the old things first, then the new ones land (CafeDrinksHutP3).
    static var T: Double { p3 ? 0.95 : 0.68 }
    static let DY = 64.0

    static func oy(_ step: Step) -> Double { step == .pick ? DY : 0 }

    var coins: Int { store?.wallet.coins ?? 0 }
    /// The chosen glass's price: paid again with every drink (no glass is ever "yours"; Shannon, 19 Nov).
    var glassPrice: Int { type.cups.first { $0.key == counter.cup }?.price ?? 0 }
    /// What serving the drink costs: its glass and what's in it.
    var total: Int { glassPrice + DK.cost(counter.adds) }
    var type: DKType { DK.types[counter.type] ?? DK.types["tea"]! }

    /// Walking in: always pick·none (the drink in progress is dropped).
    func reset() {
        counter = Counter()
        just = nil; prev = nil; leaving = nil
        go = nil; flip = nil; pay = nil; press = nil; hop = nil; buttonPop = nil
        sparks = []; serve = nil; closing = nil; noteEditing = false; shownCoins = nil
        rowsAt = nil; flyIcon = nil
        buttonIn = false
    }

    private func say(_ text: String) {
        Sound.play("ui_warn")
        cafe?.say(text)
    }

    private func block(_ seconds: Double) { cafe?.block(seconds) }

    func sparkAt(_ p: CGPoint, delay: Double = 0) {
        let s = Spark(at: p, delay: delay)
        sparks.append(s)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay + 1.0) { [weak self] in self?.sparks.removeAll { $0.id == s.id } }
    }

    /// Re-draws once an animation is over, so its clock stops.
    private func settle(after seconds: Double, _ then: (() -> Void)? = nil) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            then?()
            self?.objectWillChange.send()
        }
    }

    // MARK: Positions (phone px) the moves need

    static let slots: [Double] = [68, 148, 227, 307]                       // SLOTSALL
    static func trayB(_ x: Double) -> Double { 368 + 12 * pow((x - 187.5) / 125, 2) }
    static func bx(_ i: Int) -> Double { max(100, min(275, slots[i])) }    // dkBX
    static let shelfXs: [Double] = [80, 152, 224, 296]
    static var work: CGRect { p3 ? P3.big : CGRect(x: 160, y: 250, width: 170, height: 186) }   // mix, touch, paying
    static var mainButton: CGRect { p3 ? P3.mainButton : CGRect(x: 84, y: 624, width: 207, height: 54) }

    /// P3's places (phone px): four stands on the counter, what stands on them, their tags, the mat in front.
    enum P3 {
        static let xs: [Double] = [57, 145, 232, 319]
        static func stand(_ j: Int) -> CGRect { CGRect(x: xs[j] - 39, y: 556, width: 78, height: 49) }
        static func item(_ j: Int) -> CGRect { CGRect(x: xs[j] - 42, y: 574 - 110, width: 84, height: 110) }
        static func tag(_ j: Int) -> CGRect { CGRect(x: xs[j] - 27, y: 584, width: 60, height: 77) }
        static let mat = CGRect(x: 187.5 - 49, y: 742 - 130, width: 98, height: 130)
        /// The chosen glass on the mat (the glass step).
        static let work = CGRect(x: 187.5 - 55, y: 622, width: 110, height: 120)
        /// Mixing it (Shannon, 19 Nov: the glass is the main thing then): it rises off the mat and stands big on the
        /// counter in the middle of the screen, in front of you; you step aside to watch.
        static let big = CGRect(x: 172, y: 486 - 186, width: 152, height: 186)
        static let mainButton = CGRect(x: 84, y: 746, width: 207, height: 48)
        /// The ingredient (or touch) rows on the counter in front of the glass, with the swipe hint under them.
        static let rows = CGRect(x: 0, y: 488, width: 375, height: 244)
        static func workBox(_ step: Step) -> CGRect { step == .mix || step == .touch ? big : work }
    }

    /// A sampler drink's box on the tray (pick step, oy 64).
    static func samplerBox(_ j: Int) -> CGRect {
        CGRect(x: slots[j] - 38, y: trayB(slots[j]) + DY - 90, width: 76, height: 90)
    }
    /// The picked drink's box on the mat.
    static func matBox(_ i: Int) -> CGRect { CGRect(x: bx(i) - 48, y: 438 - 128 + DY, width: 96, height: 128) }
    static func shelfBox(_ j: Int) -> CGRect { CGRect(x: shelfXs[j] - 34, y: 472, width: 68, height: 80) }

    /// Every keyed thing's box (dkFlip's `data-dkk`).
    func keyed(_ c: Counter) -> [String: CGRect] {
        var out: [String: CGRect] = [:]
        switch c.step {
        case .pick:
            for (j, x) in DK.order.enumerated() where j != c.i { out[x] = Self.p3 ? P3.item(j) : Self.samplerBox(j) }
            if let i = c.i { out[DK.order[i]] = Self.p3 ? P3.mat : Self.matBox(i) }
        case .cup:
            for (j, g) in type.cups.enumerated() where g.key != c.cup { out[g.key] = Self.p3 ? P3.item(j) : Self.shelfBox(j) }
            if let cup = c.cup { out[cup] = Self.p3 ? P3.work : Self.work }
        default:
            break
        }
        return out
    }

    /// dkFlip: change the counter, and everything keyed glides from its old box to its new one.
    private func flip(duration: Double = 0.56, _ change: (inout Counter) -> Void) {
        let old = keyed(counter)
        var next = counter
        change(&next)
        let new = keyed(next)
        var moves: [String: (dx: Double, dy: Double, sc: Double)] = [:]
        for (k, n) in new {
            guard let o = old[k] else { continue }
            let dx = o.midX - n.midX, dy = o.maxY - n.maxY, sc = o.height / n.height
            if abs(dx) < 1 && abs(dy) < 1 && abs(sc - 1) < 0.02 { continue }
            moves[k] = (Double(dx), Double(dy), Double(sc))
        }
        counter = next
        flip = moves.isEmpty ? nil : Flip(start: Date(), duration: duration, moves: moves)
        settle(after: duration + 0.05)
    }

    /// dkGo: to another step. The glass on the mat stays put if both steps have it.
    func goTo(_ step: Step) {
        let from = counter
        let hadWork = from.step != .pick && (from.step != .cup || from.cup != nil)
        var next = counter
        next.step = step
        let hasWork = step != .pick && (step != .cup || next.cup != nil)
        just = nil
        if step != .pick { buttonIn = false }
        counter = next
        go = Go(from: from, start: Date(), keepWork: hadWork && hasWork)
        if step == .mix || step == .touch { rowsAt = Date().addingTimeInterval(CafeDrinksHutP3.land) }
        if step == .pick, next.i != nil, !buttonIn { buttonPop = Date(); buttonIn = true }
        block(Self.T + 0.08)
        settle(after: Self.T + 0.25) { [weak self] in
            if self?.go?.from == from { self?.go = nil }
        }
    }

    // MARK: Taps

    /// A sampler drink: it comes onto the mat (the one there goes back).
    func pickDrink(_ j: Int) {
        guard counter.step == .pick, serve == nil else { return }
        Sound.play("ui_pop")
        Haptics.light()
        let had = counter.i != nil
        flip { $0.i = j }
        if !had && !buttonIn { buttonPop = Date(); buttonIn = true }
    }

    /// The drink on the mat: back to the tray.
    func putBack() {
        guard counter.step == .pick, counter.i != nil else { return }
        Sound.play("deco_return")
        flip { $0.i = nil }
        buttonIn = false
    }

    func pickGlass(_ g: String) {
        guard counter.step == .cup, g != counter.cup else { return }
        Sound.play("deco_tick")
        Haptics.light()
        flip(duration: 0.68) { $0.cup = g }
    }

    /// dkToggle: in (it drops / pours in) or out (it floats out). `from`: P3, the icon's place on the counter (it hops
    /// into the glass from there).
    func toggle(_ k: String, from: CGRect? = nil) {
        guard counter.step == .mix, leaving == nil else { return }
        let c = counter
        prev = DK.hsla(DK.colour(CafeDrinkLook(dk: c.type, cup: c.cup ?? "", adds: c.adds)), fizz: c.type == "fizz", DK.alpha[c.type] ?? 0.86)
        if c.adds.contains(k) {
            Sound.play("deco_lift")
            just = nil
            leaving = k
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) { [weak self] in
                guard let self else { return }
                self.counter.adds.removeAll { $0 == k }
                self.leaving = nil
            }
            return
        }
        Sound.play("deco_place")
        Haptics.light()
        counter.adds.append(k)
        just = k
        if let from {
            let f = FlyIcon(k: k, from: from, start: Date())
            flyIcon = f
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in if self?.flyIcon == f { self?.flyIcon = nil } }
        }
    }

    func setTouch(_ t: String?) {
        guard counter.step == .touch, pay == nil else { return }
        Sound.play("ui_pop")
        counter.touch = t
        just = t == nil ? nil : "_touch"
    }

    /// The big button (the sim's dkMain), greyed or not.
    func main() {
        let c = counter
        switch c.step {
        case .pick:
            guard let i = c.i, press == nil else { return }
            Sound.play("ui_confirm")
            Haptics.medium()
            press = Date()
            sparkAt(Self.p3 ? CGPoint(x: P3.mat.midX, y: P3.mat.minY + 10) : CGPoint(x: Self.bx(i), y: 438 - 128 + Self.DY))
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.38) { [weak self] in
                guard let self else { return }
                self.press = nil
                self.counter.type = DK.order[i]
                self.counter.adds = []
                self.counter.cup = nil
                self.counter.touch = nil
                self.goTo(.cup)
            }
        case .cup:
            guard let cur = c.cup, let g = type.cups.first(where: { $0.key == cur }) else {
                Sound.play("ui_pop")
                hop = Date()
                settle(after: 0.55)
                return
            }
            // A glass is paid for with each drink, when it's served (Shannon, 19 Nov: buying it once doesn't make it
            // yours), so nothing is bought here.
            guard coins >= g.price else { say("That glass is \(g.price) coins, and you have \(coins)."); return }
            Sound.play("ui_confirm")
            goTo(.mix)
        case .mix:
            guard DK.ready(c.type, c.adds) else {
                say(c.adds.isEmpty ? "Tap an ingredient to add it to your \(type.noun)." : "\(type.n) needs \(type.need).")
                return
            }
            let total = self.total
            guard coins >= total else {
                say("That's \(total) coins with the glass, and you have \(coins). Take something out, or earn more with Activities.")
                return
            }
            Sound.play("ui_confirm")
            counter.touch = nil
            goTo(.touch)
        case .touch:
            guard pay == nil else { return }
            let total = self.total
            guard coins >= total else { say("That's \(total) coins, and you have \(coins)."); return }
            payCoins(total)
        }
    }

    /// payCoins: the coins hop out of the button into the glass while its price counts down, then it's served.
    private func payCoins(_ n: Int) {
        let before = coins
        guard store?.spend(coins: n) == true else { say("Your coins aren't ready yet. Try again in a moment."); return }
        shownCoins = before
        Sound.play("jg_buy")
        Haptics.medium()
        let k = min(8, max(3, n)), D = 0.6 + Double(k) * 0.06
        let look = workLook
        let g = CafeDrinkView.glassBox(look, width: Self.work.width, height: Self.work.height)
        let to = CGPoint(x: Self.work.minX + g.midX, y: Self.work.minY + g.minY + g.height * 0.25)
        pay = Pay(start: Date(), n: n, coins: k, length: D, from: Self.payCoinPoint(n), to: to)
        block(D + 0.14)
        DispatchQueue.main.asyncAfter(deadline: .now() + D - 0.2) { [weak self] in self?.sparkAt(CGPoint(x: to.x, y: to.y - 10)) }
        DispatchQueue.main.asyncAfter(deadline: .now() + D + 0.14) { [weak self] in self?.finish(paid: n, glass: g) }
    }

    /// Where the coin sits on "Serve drink ◎N" (the button's text is centred).
    static func payCoinPoint(_ n: Int) -> CGPoint {
        let font = UIFont.systemFont(ofSize: 20, weight: .heavy)
        let rounded = font.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: 20) } ?? font
        let a = ("Serve drink" as NSString).size(withAttributes: [.font: rounded]).width
        let b = ("\(n)" as NSString).size(withAttributes: [.font: rounded]).width
        let total = a + 5 + 22 + 3 + b
        return CGPoint(x: mainButton.midX - total / 2 + a + 5 + 11, y: mainButton.midY)
    }

    /// dkFinish: it's made. Into the bag now; the serving tray opens over the hut.
    private func finish(paid: Int, glass: CGRect) {
        let c = counter
        let look = CafeDrinkLook(dk: c.type, cup: c.cup ?? "", adds: c.adds, touch: c.touch)
        let sec = DK.secret(look)
        let first = sec.map { cafe?.foundSecrets.insert($0.name).inserted ?? false } ?? false
        let item = CafeDrink(name: DK.name(look), look: look, by: store?.uid ?? "me", cost: paid, secret: sec != nil)
        cafe?.bag.append(.drink(item))
        pay = nil
        let from = glass.offsetBy(dx: Self.work.minX, dy: Self.work.minY)
        serve = Serve(drink: item, first: first, from: from, start: Date())
        if first {
            sparkAt(CGPoint(x: 187.5, y: 262), delay: 0.7)
            Sound.play("ui_found")
        }
        settle(after: 1.5)
    }

    var workLook: CafeDrinkLook {
        let c = counter
        return CafeDrinkLook(dk: c.type, cup: c.cup ?? "", adds: c.step == .cup ? [] : c.adds, touch: c.step == .touch ? c.touch : nil)
    }

    // MARK: The serving tray

    /// Take a sip (Shannon, 19 Nov: the basket is shelved, so a drink you make is sipped or given): the tray closes
    /// and you take a few slow sips of it (the gift nook's sip moment). It's drunk, so it leaves your bag.
    func sip() {
        guard var s = serve, s.leaving == nil else { return }
        Haptics.success()
        Sound.play("ui_found")
        s.leaving = Date()
        serve = s
        let drink = s.drink
        cafe?.bag.removeAll { $0.id == drink.id }
        block(0.6 + NookSipMoment.length)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) { [weak self] in
            self?.close {
                guard let self else { return }
                self.sipping = Sip(drink: drink, start: Date())
                DispatchQueue.main.asyncAfter(deadline: .now() + NookSipMoment.length) { [weak self] in
                    if self?.sipping?.drink.id == drink.id { self?.sipping = nil }
                }
            }
        }
    }

    /// Give on the front: the card flips to ask who it's for.
    func flipCard() {
        guard var s = serve, !s.flipped, s.leaving == nil else { return }
        Sound.play("ui_card")
        s.flipped = true
        serve = s
    }

    func pickFriend(_ uid: String) {
        guard var s = serve, s.leaving == nil else { return }
        Sound.play("ui_pop")
        Haptics.selection()
        s.who = uid
        serve = s
    }

    func setNote(_ text: String) {
        guard var s = serve else { return }
        s.note = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))
        s.notePulseAt = Date()
        serve = s
    }

    /// Give on the back: nobody picked → the faces shake; else off it goes.
    func give() {
        guard var s = serve, s.leaving == nil else { return }
        guard s.flipped else { flipCard(); return }
        guard let who = s.who else {
            Sound.play("ui_warn")
            s.shakeAt = Date()
            serve = s
            return
        }
        Sound.play("ui_found")
        Haptics.success()
        s.leaving = Date()
        s.giving = true
        serve = s
        let drink = s.drink, note = s.note
        block(0.8)
        // off at once: the loading screen (or, for a friend with no room, their nook) fades in while the drink lifts
        // away; the hut resets underneath
        cafe?.give(drink: drink, to: who, note: note)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.42) { [weak self] in self?.close {} }
    }

    /// The tray fades (220 ms) and the hut is drawn again at pick·none (the view jumps down, no pan).
    private func close(_ then: @escaping () -> Void) {
        closing = Date()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { [weak self] in
            guard let self else { return }
            self.reset()
            then()
        }
    }
}
