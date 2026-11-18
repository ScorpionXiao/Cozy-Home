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
        var leaving: Date? = nil        // Keep or Give pressed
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
    @Published var noteEditing = false
    /// The HUD's coins stay as they were while the drink is served (they update when it closes).
    @Published var shownCoins: Int?

    weak var cafe: CafeModel?
    weak var store: HouseStore?
    private var buttonIn = false

    static let T = 0.68
    static let DY = 64.0

    static func oy(_ step: Step) -> Double { step == .pick ? DY : 0 }

    var coins: Int { store?.wallet.coins ?? 0 }
    var type: DKType { DK.types[counter.type] ?? DK.types["tea"]! }

    /// Walking in: always pick·none (the drink in progress is dropped).
    func reset() {
        counter = Counter()
        just = nil; prev = nil; leaving = nil
        go = nil; flip = nil; pay = nil; press = nil; hop = nil; buttonPop = nil
        sparks = []; serve = nil; closing = nil; noteEditing = false; shownCoins = nil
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
    static let work = CGRect(x: 160, y: 250, width: 170, height: 186)
    static let mainButton = CGRect(x: 84, y: 624, width: 207, height: 54)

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
            for (j, x) in DK.order.enumerated() where j != c.i { out[x] = Self.samplerBox(j) }
            if let i = c.i { out[DK.order[i]] = Self.matBox(i) }
        case .cup:
            for (j, g) in type.cups.enumerated() where g.key != c.cup { out[g.key] = Self.shelfBox(j) }
            if let cup = c.cup { out[cup] = Self.work }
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

    /// dkToggle: in (it drops / pours in) or out (it floats out).
    func toggle(_ k: String) {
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
            sparkAt(CGPoint(x: Self.bx(i), y: 438 - 128 + Self.DY))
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
            if g.price > 0, store?.ownsCafeGlass(cur) != true {
                guard coins >= g.price else { say("That glass is \(g.price) coins, and you have \(coins)."); return }
                guard store?.buyCafeGlass(cur, price: g.price) == true else { say("Your coins aren't ready yet. Try again in a moment."); return }
                Sound.play("jg_buy")
            } else {
                Sound.play("ui_confirm")
            }
            goTo(.mix)
        case .mix:
            guard DK.ready(c.type, c.adds) else {
                say(c.adds.isEmpty ? "Tap an ingredient to add it to your \(type.noun)." : "\(type.n) needs \(type.need).")
                return
            }
            let total = DK.cost(c.adds)
            guard coins >= total else {
                say("That's \(total) coins, and you have \(coins). Take something out, or earn more with Activities.")
                return
            }
            Sound.play("ui_confirm")
            counter.touch = nil
            goTo(.touch)
        case .touch:
            guard pay == nil else { return }
            let total = DK.cost(c.adds)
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

    /// Keep: the drink drops into the basket, which bounces.
    func keep() {
        guard var s = serve, s.leaving == nil else { return }
        Sound.play("deco_putaway")
        s.leaving = Date()
        serve = s
        let name = s.drink.name
        block(0.8)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.52) { [weak self] in
            self?.close {
                self?.cafe?.basketBounce = Date()
                self?.cafe?.say("\(name) is in your bag. Sip it or give it from there.")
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
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.42) { [weak self] in
            self?.close { self?.cafe?.give(drink: drink, to: who, note: note) }
        }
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
