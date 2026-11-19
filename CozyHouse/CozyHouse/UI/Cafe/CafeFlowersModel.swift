import SwiftUI

/// The greenhouse's bouquet table (the sim's `S.fl` and its actions: addStem, bqDown, toFront, the note, Start again,
/// finishBouquet, showBouquet's Keep and Give, pickFriend). Coins are the player's real coins, paid on Wrap.
@MainActor
final class CafeFlowersModel: ObservableObject {
    /// A stem flying in from its bucket (drawBq's S.fly): from the bucket's centre, 40% down its box.
    struct Fly: Equatable { let index: Int; let from: CGPoint; let start: Date }
    /// The finished bouquet board (showBouquet).
    struct Reveal {
        let item: CafeBouquet
        let from: CGRect?               // the bouquet's box on the table, where it lifts off
        let start: Date
        var keeping: Date? = nil        // Keep: it shrinks into the basket
        var closing: Date? = nil        // the board fades
    }
    /// A finger on the bouquet (bqDown): the stem it picked, where it started, and whether it has moved yet.
    private struct Drag { let i: Int; let a0: Double; let h0: Double; var moved = false }
    enum NoteFor { case table, gift }

    @Published var arr: [CafeStem] = []
    @Published var note = ""
    let wrap = "kraft"
    let ribbon = "coral"
    /// The stem being dragged (drawn in front, with a shadow), and whether it's pulled out (it goes back).
    @Published var hold: Int?
    @Published var out = false
    @Published var fly: Fly?
    @Published var reveal: Reveal?
    /// The friend sheet (pickFriend), for this bouquet.
    @Published var giving: CafeBouquet?
    @Published var sheetUp = false
    /// When the sheet started sliding up, and down (it's drawn from the clock, like the rest of the café's moves).
    @Published var sheetAt: Date?
    @Published var sheetClosing: Date?
    @Published var noteFor: NoteFor?

    weak var cafe: CafeModel?
    weak var store: HouseStore?
    private var drag: Drag?
    private var dragIgnored = false
    private var dragHint = false

    var total: Int { FL.cost(arr) }
    var coins: Int { store?.wallet.coins ?? 0 }
    var look: CafeBouquetLook { CafeBouquetLook(stems: arr.map(\.s), arr: arr, wrap: wrap, ribbon: ribbon) }
    /// What the table draws right now (the held stem last).
    var layers: [FLLayer] { FL.layers(look, hold: hold, out: out) }

    private func say(_ text: String, warn: Bool = false) {
        if warn { Sound.play("ui_warn") }
        cafe?.say(text)
    }

    // MARK: Adding a flower (addStem)

    /// A bucket (or its price tag) was tapped: the flower flies in from `from` (its box on the board).
    func addStem(_ k: String, from box: CGRect) {
        guard reveal == nil, drag == nil else { return }
        guard arr.count < FL.maxStems else { say("That's a full bouquet (\(FL.maxStems) stems).", warn: true); return }
        let p = FL.place(k, after: arr)
        Sound.play("deco_place")
        Haptics.light()
        fly = Fly(index: arr.count, from: CGPoint(x: box.midX, y: box.minY + box.height * 0.4), start: Date())
        arr.append(CafeStem(s: k, a: p.a, h: p.h))
        if !dragHint {
            dragHint = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) { [weak self] in
                self?.say("Drag a flower to move it, tap it to bring it to the front, and pull it way up to put it back.")
            }
        }
    }

    // MARK: Arranging (bqDown, toFront)

    /// The finger went down at `start` and is now at `at` (board px).
    func dragChanged(start: CGPoint, at: CGPoint) {
        if drag == nil {
            guard !dragIgnored, reveal == nil else { return }
            let o = FL.origin
            guard let i = FLHit.pick(layers, (start.x - o.x) / FL.bk, (start.y - o.y) / FL.bk), arr.indices.contains(i) else {
                dragIgnored = true
                return
            }
            drag = Drag(i: i, a0: arr[i].a, h0: arr[i].h)
        }
        guard var d = drag, arr.indices.contains(d.i) else { return }
        let dx = at.x - start.x, dy = at.y - start.y
        if !d.moved {
            guard hypot(dx, dy) >= 6 else { return }       // a few px of slack, so a tap never nudges it
            d.moved = true
            drag = d
            fly = nil
            hold = d.i
            Sound.play("deco_lift")
        }
        let lift = d.h0 - dy / FL.bk
        var it = arr[d.i]
        it.h = max(-10, min(170, lift))
        let am = FL.tiltMax(it.h)
        it.a = max(-am, min(am, d.a0 + dx * 0.45))
        arr[d.i] = it
        let pulled = lift > 250                             // pulled well past its highest point: it goes back
        if pulled != out { out = pulled }
    }

    func dragEnded() {
        defer { drag = nil; dragIgnored = false }
        guard let d = drag, arr.indices.contains(d.i) else { return }
        if !d.moved { toFront(d.i); return }                // a tap brings that flower to the front
        hold = nil
        if out {
            let it = arr.remove(at: d.i)
            out = false
            Sound.play("deco_return")
            // (the sim says "+{price} coins", but nothing was paid yet: stems are paid for on Wrap)
            say("\(FL.names[it.s] ?? it.s) back in its bucket.")
        } else {
            Sound.play("deco_place")
        }
    }

    func toFront(_ i: Int) {
        guard arr.indices.contains(i), i != arr.count - 1 else { return }   // already in front: nothing to do
        Sound.play("deco_tick")
        fly = nil
        arr.append(arr.remove(at: i))
    }

    /// Start again: every flower back in its bucket (and the note gone, like the sim's freshFl()).
    func clear() {
        guard !arr.isEmpty else { return }
        Sound.play("deco_return")
        arr = []; note = ""; hold = nil; out = false; fly = nil
        say("All the flowers are back in their buckets.")
    }

    // MARK: The note

    func setNote(_ text: String?, for target: NoteFor) {
        noteFor = nil
        guard let text else { return }
        let t = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))
        switch target {
        case .table:
            note = t
            if !t.isEmpty { say("Your note is tied to the bouquet. Tap the card to change it.") }
        case .gift:
            guard var g = giving else { return }
            g.note = t
            giving = g
            if let i = cafe?.bag.firstIndex(where: { $0.id == g.id }) { cafe?.bag[i] = .bouquet(g) }
        }
    }

    // MARK: Wrap (finishBouquet)

    func wrapIt() {
        guard !arr.isEmpty, reveal == nil else { return }
        let cost = total
        guard coins >= cost else {
            say("That's \(cost) coins, and you have \(coins). Put a flower back, or earn more with Activities.", warn: true)
            return
        }
        guard store?.spend(coins: cost) == true else { say("Your coins aren't ready yet. Try again in a moment.", warn: true); return }
        Sound.play("jg_buy")
        Haptics.medium()
        let stems = arr.map(\.s)
        let item = CafeBouquet(name: FL.name(stems), look: CafeBouquetLook(stems: stems, arr: arr, wrap: wrap, ribbon: ribbon),
                               by: store?.uid ?? "me", cost: cost, note: note)
        let from = tableBox()
        cafe?.bag.append(.bouquet(item))
        arr = []; note = ""; hold = nil; out = false; fly = nil
        reveal = Reveal(item: item, from: from, start: Date())
        cafe?.block(0.75)
    }

    /// Where the bouquet is on the table right now (the union of its pictures' boxes, and the note card).
    func tableBox() -> CGRect? {
        let o = FL.origin
        var box = CGRect.null
        for l in layers {
            let r = FL.rect(l, k: FL.bk, ox: o.x, oy: o.y)
            box = box.union(FL.turnedBox(r, l))
        }
        if !note.isEmpty {
            let card = CGRect(x: o.x + 18, y: o.y - 58, width: 78, height: CafeFlowersModel.cardHeight(note, width: 78, size: 10, padding: 11))
            box = box.union(card.applying(CGAffineTransform(translationX: -card.midX, y: -card.midY)
                .concatenating(CGAffineTransform(rotationAngle: 7 * .pi / 180))
                .concatenating(CGAffineTransform(translationX: card.midX, y: card.midY))))
        }
        return box.isNull ? nil : box
    }

    /// A handwritten card's height for its text (Chalkboard, `width` wide with its 1.5 border and padding).
    static func cardHeight(_ text: String, width: CGFloat, size: CGFloat, padding: CGFloat) -> CGFloat {
        let font = UIFont(name: "ChalkboardSE-Regular", size: size) ?? .systemFont(ofSize: size)
        let r = (text as NSString).boundingRect(with: CGSize(width: width - 12 - 3, height: 1000), options: .usesLineFragmentOrigin,
                                                attributes: [.font: font], context: nil)
        return ceil(r.height) + padding + 3
    }

    // MARK: The finished bouquet board (showBouquet)

    /// Keep: it shrinks into the basket; the board fades at 330 ms.
    func keep() {
        guard var r = reveal, r.keeping == nil, r.closing == nil else { return }
        Sound.play("deco_putaway")
        r.keeping = Date()
        reveal = r
        cafe?.block(0.6)
        let name = r.item.name
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.33) { [weak self] in
            self?.closeBoard {
                self?.cafe?.say("You kept \(name)\u{00A0}♡")        // (the basket is shelved for now)
            }
        }
    }

    /// Give: the board fades, then the friend sheet (the bouquet is already in the bag).
    func giveTapped() {
        guard let r = reveal, r.keeping == nil, r.closing == nil else { return }
        Sound.play("ui_card")
        cafe?.block(0.3)
        let item = r.item
        closeBoard { [weak self] in self?.openSheet(item) }
    }

    private func closeBoard(_ then: @escaping () -> Void) {
        guard var r = reveal else { return }
        r.closing = Date()
        reveal = r
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            self?.reveal = nil
            then()
        }
    }

    // MARK: Giving (pickFriend)

    func openSheet(_ item: CafeBouquet) {
        giving = item
        sheetUp = true
        sheetAt = Date()
        sheetClosing = nil
    }

    /// The sheet slides down (300 ms) and the scrim fades; then `then`.
    func closeSheet(_ then: (() -> Void)? = nil) {
        guard sheetUp else { return }
        sheetUp = false
        sheetClosing = Date()
        cafe?.block(0.3)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self, !self.sheetUp else { return }
            self.giving = nil
            self.sheetClosing = nil
            then?()
        }
    }

    /// A friend picked: off it goes, with its note.
    func give(to friend: String) {
        guard let g = giving, sheetUp else { return }
        Sound.play("ui_found")
        Haptics.success()
        cafe?.give(.bouquet(g), to: friend, note: g.note)       // their gift nook fades in over the sheet (CafeDelivery)
        closeSheet()
    }

    // MARK: Leaving

    /// Walking out mid-drag or with the board up: let go of everything (the table itself stays as it is).
    func settle() {
        drag = nil; dragIgnored = false; hold = nil; out = false; fly = nil
    }
}
