import SwiftUI

// The gift nook up close (Shannon, 17 Nov; her café sim's `S.screen = 'tray'`, spec §8-10). Your room's gift nook
// hangs on the back wall; tapping it zooms the room in until its nook lies on this close-up's, the blind rolls up, and
// the gifts friends gave you stand in its two trays, each with the giver's face (and a note, if there is one). Tap one:
// it rises into a warm glow over the giver's note. A drink: "Take a sip"; a bouquet: "Keep it"; either: "Save for
// later" (into your café basket). The back arrow puts it back on the shelf, or zooms back out to the room.
//
// Everything is laid out on the sim's 375 x 812 board (CafeBoard), in its numbers.

/// The sim's nook numbers (data/other-layout.json → nook, giftOpen).
enum NookLayout {
    /// The close-up nook: `cf_room_nook_open` / `_closed` / `_top` (502 x 872 px) drawn 320 wide at (27.5, 110).
    static let k: CGFloat = 320.0 / 502.0
    static let box = CGRect(x: 27.5, y: 110, width: 320, height: 320.0 * 872.0 / 502.0)
    /// Where each gift stands: bottom centre (x, y) and the box it's fitted into; three in each tray.
    static let slots: [Slot] = [Slot(x: 116.5, y: 440, w: 76, h: 90), Slot(x: 188.5, y: 440, w: 76, h: 90),
                                Slot(x: 260.5, y: 440, w: 76, h: 90), Slot(x: 116.5, y: 555.5, w: 76, h: 82),
                                Slot(x: 188.5, y: 555.5, w: 76, h: 82), Slot(x: 260.5, y: 555.5, w: 76, h: 82)]
    /// The trays' front rims (picture rows) and their sides (picture columns): drawn again over the gifts.
    static let rims: [(CGFloat, CGFloat)] = [(509.5, 582), (690.5, 762)]
    static let rimX: (CGFloat, CGFloat) = (50, 455)
    /// The blind: its weight bar (rows r0-r1, columns x0-x1) climbs until its bottom is at row `top`.
    static let blind = (r0: CGFloat(724), r1: CGFloat(746), x0: CGFloat(58), x1: CGFloat(447), top: CGFloat(288))
    /// The opened gift: bottom centre and box.
    static let go = Slot(x: 187.5, y: 388, w: 150, h: 165)

    struct Slot: Equatable {
        let x: CGFloat
        let y: CGFloat
        let w: CGFloat
        let h: CGFloat
    }

    /// A picture row/column of the nook → board px.
    static func y(_ row: CGFloat) -> CGFloat { row * k }
}

/// The zoom between your room and the close-up (the sim's nookZoom): one scale about one fixed point, mapping the
/// room's little nook (on screen) onto the close-up's big one.
struct NookZoom: Equatable {
    let s: CGFloat
    let anchor: UnitPoint
    var closing = false

    /// `room`: the nook's picture in the room, in screen points.
    init?(room r: CGRect, screen: CGSize) {
        guard r.width > 1, screen.width > 0, screen.height > 0 else { return nil }
        let k = min(screen.width / 375, screen.height / 812)
        let ox = (screen.width - 375 * k) / 2, oy = (screen.height - 812 * k) / 2
        let c = CGRect(x: ox + NookLayout.box.minX * k, y: oy + NookLayout.box.minY * k,
                       width: NookLayout.box.width * k, height: NookLayout.box.height * k)
        let s = c.width / r.width
        guard abs(s - 1) > 0.02 else { return nil }
        self.s = s
        anchor = UnitPoint(x: (c.minX - s * r.minX) / (1 - s) / screen.width,
                           y: (c.minY - s * r.minY) / (1 - s) / screen.height)
    }
}

/// Scale by s^(t + base) about the zoom's fixed point (the scale grows by the same ratio each moment, so the move
/// feels steady), and fade by t. Animatable, so SwiftUI animates t, not the scale.
struct NookZoomEffect: ViewModifier, Animatable {
    var t: Double
    let s: CGFloat
    var base: Double = 0
    let anchor: UnitPoint
    /// Opacity for a t (nil: always 1).
    var fade: ((Double) -> Double)? = nil

    var animatableData: Double {
        get { t }
        set { t = newValue }
    }

    func body(content: Content) -> some View {
        content
            .scaleEffect(pow(s, CGFloat(t + base)), anchor: anchor)
            .opacity(fade.map { $0(t) } ?? 1)
    }
}

// MARK: - The model

@MainActor
final class GiftNookModel: ObservableObject {
    enum Leaving: Equatable { case back, keep, save }

    struct Opened: Equatable {
        let gift: GiftRecord
        let slot: NookLayout.Slot
        let start: Date
        var leaving: Leaving? = nil
        var leftAt: Date? = nil
    }

    struct Sip: Equatable {
        let gift: GiftRecord
        let start: Date
    }

    @Published var opened: Opened?
    @Published var sip: Sip?
    @Published var toast: String?
    @Published var basketBounce: Date?
    /// When the blind started rolling up (the nook was tapped).
    @Published var blindStart: Date?
    /// No taps (a zoom or a move is running).
    @Published var busy = false
    weak var store: HouseStore?
    private var toastToken = 0
    private var busyToken = 0

    /// Gifts you've looked at (their "new" tag goes), kept on the phone.
    @Published private(set) var seen: Set<String> = Set(UserDefaults.standard.stringArray(forKey: GiftNookModel.seenKey) ?? [])
    private static let seenKey = "giftNookSeen"

    /// Opening: the blind starts rolling as the zoom ends; no taps until the zoom is done.
    func arrive(_ store: HouseStore) {
        self.store = store
        opened = nil
        sip = nil
        toast = nil
        blindStart = Date()
        block(0.88)
    }

    func leave() {
        opened = nil
        sip = nil
        toast = nil
        block(0.75)
    }

    func block(_ seconds: Double) {
        busyToken += 1
        let token = busyToken
        busy = true
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            if self?.busyToken == token { self?.busy = false }
        }
    }

    func say(_ text: String) {
        toastToken += 1
        let token = toastToken
        toast = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.8) { [weak self] in
            if self?.toastToken == token { self?.toast = nil }
        }
    }

    func isNew(_ g: GiftRecord) -> Bool { !seen.contains(g.id) }

    func name(_ g: GiftRecord) -> String { store?.giftFriendName(g.from) ?? "A friend" }

    // MARK: Opening one (openGift)

    func open(_ g: GiftRecord, slot: NookLayout.Slot) {
        guard opened == nil, sip == nil, !busy else { return }
        Haptics.light()
        Sound.play("ui_card")
        opened = Opened(gift: g, slot: slot, start: Date())
        if !seen.contains(g.id) {
            seen.insert(g.id)
            UserDefaults.standard.set(Array(seen.suffix(400)), forKey: Self.seenKey)
        }
        block(0.6)
    }

    /// The back arrow or the dim: it goes back to its spot on the shelf.
    func putBack() {
        guard var o = opened, o.leaving == nil else { return }
        Sound.play("ui_back")
        o.leaving = .back
        o.leftAt = Date()
        opened = o
        block(0.42)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            if self?.opened?.leaving == .back { self?.opened = nil }
        }
    }

    /// A drink: the close-up of you taking a few slow sips (the sim's sipMoment); the giver sees it.
    func takeSip() {
        guard let o = opened, o.leaving == nil else { return }
        Haptics.success()
        Sound.play("ui_found")
        store?.openGift(o.gift, how: "sip")
        opened = nil
        sip = Sip(gift: o.gift, start: Date())
        block(NookSipMoment.length + 0.1)
        let name = name(o.gift)
        DispatchQueue.main.asyncAfter(deadline: .now() + NookSipMoment.length) { [weak self] in
            guard let self, self.sip?.gift.id == o.gift.id else { return }
            self.sip = nil
            self.say("\(name) will see you had a sip\u{00A0}♡")
        }
    }

    /// A bouquet: you keep it (hearts, then it goes in your basket; there are no vases yet).
    func keep() {
        guard var o = opened, o.leaving == nil else { return }
        Haptics.success()
        Sound.play("ui_found")
        store?.openGift(o.gift, how: "saved")
        o.leaving = .keep
        o.leftAt = Date()
        opened = o
        block(1.6)
        let name = name(o.gift), thing = o.gift.item.lowerName
        DispatchQueue.main.asyncAfter(deadline: .now() + NookOpenedGift.keepLength) { [weak self] in
            guard let self, self.opened?.gift.id == o.gift.id else { return }
            self.opened = nil
            self.basketBounce = Date()
            Sound.play("deco_putaway")
            self.say("Your \(thing) is in your basket. \(name) will see you kept it\u{00A0}♡")
        }
    }

    /// "Save for later": out of the nook, into your basket.
    func save() {
        guard var o = opened, o.leaving == nil else { return }
        Haptics.light()
        Sound.play("deco_putaway")
        store?.openGift(o.gift, how: "saved")
        o.leaving = .save
        o.leftAt = Date()
        opened = o
        block(0.7)
        let thing = o.gift.item.name
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.62) { [weak self] in
            guard let self, self.opened?.gift.id == o.gift.id else { return }
            self.opened = nil
            self.basketBounce = Date()
            self.say("\(thing) is in your basket for later.")
        }
    }

    /// The basket: what's in it (a panel to open it comes later).
    func basketTapped() {
        Sound.play("ui_pop")
        let bag = store?.cafeBag ?? []
        guard !bag.isEmpty else {
            say("Your basket is empty. Make something at the café, or save a gift for later.")
            return
        }
        let drinks = bag.filter { $0.kind == "drink" }.count, bouquets = bag.count - drinks
        var parts: [String] = []
        if drinks > 0 { parts.append("\(drinks) \(drinks == 1 ? "drink" : "drinks")") }
        if bouquets > 0 { parts.append("\(bouquets) \(bouquets == 1 ? "bouquet" : "bouquets")") }
        say("\(parts.joined(separator: " and ")) in your basket.")
    }
}

// MARK: - The close-up

/// Full screen over your room. `t` runs 0 → 1 as it zooms in (and back to 0 as it zooms out), animated by HouseView.
struct GiftNookView: View {
    @EnvironmentObject var store: HouseStore
    @ObservedObject var model: GiftNookModel
    let zoom: NookZoom
    let t: Double
    let onBack: () -> Void

    var body: some View {
        let closing = zoom.closing
        // The bark comes in as the room fades (from 40% of the zoom); going out, everything fades by 55%.
        let backFade: (Double) -> Double = closing ? { min(1, max(0, ($0 - 0.45) / 0.55)) } : { min(1, max(0, ($0 - 0.4) / 0.6)) }
        let shelfFade: ((Double) -> Double)? = closing ? backFade : nil
        ZStack {
            CafeBoard {
                CafeImage(name: "cf_bg_tray").frame(width: 375, height: 812)
            }
            .contentShape(Rectangle())
            .onTapGesture {}
            .modifier(NookZoomEffect(t: t, s: 1, anchor: .center, fade: backFade))

            CafeBoard(backdrop: false) { shelf }
                .modifier(NookZoomEffect(t: t, s: zoom.s, base: -1, anchor: zoom.anchor, fade: shelfFade))

            CafeBoard(backdrop: false) { hud }
                .modifier(NookZoomEffect(t: t, s: 1, anchor: .center, fade: backFade))

            CafeBoard(backdrop: false) {
                ZStack(alignment: .topLeading) {
                    if let o = model.opened { NookOpenedGift(model: model, opened: o) }
                    if let sip = model.sip {
                        NookSipMoment(sip: sip, item: sip.gift.item,
                                      me: Characters.named(store.displayLook(of: store.uid).character)?.picture(.front))
                    }
                    CafeToast(text: model.toast)
                }
                .frame(width: 375, height: 812, alignment: .topLeading)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(!model.busy && !closing)
        .accessibilityAddTraits(.isModal)
    }

    private var gifts: [GiftRecord] { store.giftsWaiting }

    // MARK: The nook and its trays

    private var shelf: some View {
        let shown = Array(gifts.prefix(NookLayout.slots.count))
        let box = NookLayout.box
        return ZStack(alignment: .topLeading) {
            CafeImage(name: "cf_room_nook_open")
                .frame(width: box.width, height: box.height)
                .shadow(color: Color(red: 60 / 255, green: 35 / 255, blue: 20 / 255).opacity(0.3), radius: 2.5, y: 6)
                .placed(box.minX, box.minY, box.width, box.height)
            ForEach(Array(shown.enumerated()), id: \.element.id) { i, g in
                giftInSlot(g, NookLayout.slots[i])
            }
            ForEach(0..<NookLayout.rims.count, id: \.self) { i in
                let (a, b) = NookLayout.rims[i]
                CafeImage(name: "cf_room_nook_open")
                    .frame(width: box.width, height: box.height)
                    .clipShape(BoardRect(rect: CGRect(x: NookLayout.y(NookLayout.rimX.0), y: NookLayout.y(a),
                                                      width: NookLayout.y(NookLayout.rimX.1 - NookLayout.rimX.0),
                                                      height: NookLayout.y(b - a))))
                    .placed(box.minX, box.minY, box.width, box.height)
                    .allowsHitTesting(false)
            }
            ForEach(Array(shown.enumerated()), id: \.element.id) { i, g in
                tags(g, NookLayout.slots[i])
            }
            if gifts.count > NookLayout.slots.count {
                Text("+\(gifts.count - NookLayout.slots.count) waiting")
                    .font(CF.font(13)).foregroundStyle(.white)
                    .padding(.horizontal, 10).frame(height: 24)
                    .background(Capsule().fill(Color(hex: "#E0563B")))
                    .overlay(Capsule().strokeBorder(CF.cream, lineWidth: 2))
                    .fixedSize()
                    .position(x: 187.5, y: 662)
            }
            if gifts.isEmpty {
                Text("Nothing here right now. When a friend gives you something, it waits here for you.")
                    .font(CF.font(13.5, .bold)).foregroundStyle(CF.ink)
                    .multilineTextAlignment(.center).lineSpacing(3)
                    .padding(.horizontal, 14).padding(.vertical, 12)
                    .frame(width: 295)
                    .background(RoundedRectangle(cornerRadius: 16).fill(CF.cream.opacity(0.95)))
                    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(CF.line, lineWidth: 2.5))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(width: 375, alignment: .center)
                    .position(x: 187.5, y: 360 + 45)
            }
            NookBlind(start: model.blindStart)
                .placed(box.minX, box.minY, box.width, box.height)
        }
        .frame(width: 375, height: 812, alignment: .topLeading)
    }

    private func giftInSlot(_ g: GiftRecord, _ s: NookLayout.Slot) -> some View {
        let hidden = model.opened?.gift.id == g.id
        return ZStack {
            Color.white.opacity(0.001)
            NookGiftArt(item: g.item, width: s.w, height: s.h, live: false)
                .opacity(hidden ? 0 : 1)
        }
            .frame(width: s.w, height: s.h)
            .contentShape(Rectangle())
            .onTapGesture { model.open(g, slot: s) }
            .accessibilityElement()
            .accessibilityLabel("\(g.item.name) from \(model.name(g))")
            .accessibilityAddTraits(.isButton)
            .standing(s.x, s.y, s.w, s.h)
    }

    /// The giver's face on the tray's rim, the "new" tag, and the note parchment if there's a note.
    private func tags(_ g: GiftRecord, _ s: NookLayout.Slot) -> some View {
        let friend = CafeFriend.of(g.from, store: store)
        let hidden = model.opened?.gift.id == g.id
        return ZStack(alignment: .topLeading) {
            if !g.note.isEmpty {
                NoteParchment()
                    .frame(width: 21, height: 18)
                    .rotationEffect(.degrees(-12))
                    .position(x: s.w / 2 - 26 + 10.5, y: s.h * 0.86 - 9)
            }
            CafeFace(friend: friend, size: 26)
                .overlay(Circle().strokeBorder(CF.line, lineWidth: 2))
                .position(x: s.w + 6 - 13, y: s.h + 16 - 13)
            if model.isNew(g) {
                Text("new")
                    .font(CF.font(10)).foregroundStyle(.white)
                    .padding(.horizontal, 6).frame(height: 16)
                    .background(Capsule().fill(Color(hex: "#E0563B")))
                    .overlay(Capsule().strokeBorder(CF.cream, lineWidth: 1.5))
                    .fixedSize()
                    .frame(width: 60, height: 16, alignment: .leading)
                    .position(x: -6 + 30, y: 10)            // top left (the sim's bottom left ran into the next face)
            }
        }
        .frame(width: s.w, height: s.h, alignment: .topLeading)
        .opacity(hidden ? 0 : 1)
        .allowsHitTesting(false)
        .standing(s.x, s.y, s.w, s.h)
    }

    // MARK: HUD

    private var hud: some View {
        ZStack(alignment: .topLeading) {
            CafeBackArrow { onBack() }
                .accessibilityLabel("Back to your room")
            CafeSign(title: "Gift nook", subtitle: "From your friends")
            CafeCoins(coins: store.wallet.coins)
            CafeBasket(count: store.cafeBag.count, bounce: model.basketBounce) { model.basketTapped() }
                .opacity(model.opened == nil || model.opened?.leaving == .save || model.opened?.leaving == .keep ? 1 : 0)
                .animation(.easeOut(duration: 0.3), value: model.opened?.leaving)
        }
        .frame(width: 375, height: 812, alignment: .topLeading)
    }
}

/// A rectangle in the view's own coordinates (to clip a picture to part of it).
struct BoardRect: Shape {
    let rect: CGRect
    func path(in _: CGRect) -> Path { Path(rect) }
}

/// A drink or a bouquet standing in a W x H box (the sim's `art(look, kind, W, H, standing)`).
struct NookGiftArt: View {
    let item: CafeGiftItem
    let width: CGFloat
    let height: CGFloat
    var live = true

    var body: some View {
        switch item {
        case .drink(let d): CafeDrinkView(look: d.look, width: width, height: height, standing: true, live: live)
        case .bouquet(let b): CafeBouquetView(look: b.look, width: width, height: height, standing: true)
        }
    }
}

// MARK: - The blind rolling up (rollBlind)

/// The closed nook's blind over the open nook: its weight bar climbs, the fabric above it getting shorter, until the
/// bar slides up behind the canopy's scalloped edge; then the whole blind fades (no roll, no bow).
struct NookBlind: View {
    let start: Date?

    var body: some View {
        CafeClock(start: start, length: 2.1) { t in
            let b = NookLayout.blind, k = NookLayout.k
            let p = t.isFinite ? Ease(0.5, 0, 0.3, 1)(phase(t, 1.15, delay: 0.7)) : 1
            let dy = (b.top - b.r1) * k * p
            let edge = b.r0 + (b.top - b.r1) * p                          // picture row where the fabric ends
            let fade = t.isFinite ? 1 - phase(t, 0.2, delay: 0.7 + 1.09) : 0
            ZStack(alignment: .topLeading) {
                CafeImage(name: "cf_room_nook_closed")
                    .clipShape(FabricCut(edge: edge * k, base: b.r1 * k))
                CafeImage(name: "cf_room_nook_closed")
                    .clipShape(BoardRect(rect: CGRect(x: b.x0 * k, y: b.r0 * k, width: (b.x1 - b.x0) * k, height: (b.r1 - b.r0) * k)))
                    .offset(y: dy)
                CafeImage(name: "cf_room_nook_top")
            }
            .opacity(fade)
        }
        .allowsHitTesting(false)
    }
}

/// The fabric above `edge` and the nook's base below `base` (the band between shows the open nook).
private struct FabricCut: Shape {
    let edge: CGFloat
    let base: CGFloat
    func path(in r: CGRect) -> Path {
        var p = Path(CGRect(x: 0, y: 0, width: r.width, height: max(0, edge)))
        p.addRect(CGRect(x: 0, y: base, width: r.width, height: r.height - base))
        return p
    }
}

// MARK: - An opened gift (#gopen)

struct NookOpenedGift: View {
    @ObservedObject var model: GiftNookModel
    let opened: GiftNookModel.Opened
    @EnvironmentObject var store: HouseStore

    static let keepLength = 1.55

    var body: some View {
        TimelineView(.animation) { ctx in
            content(ctx.date)
        }
        .frame(width: 375, height: 812, alignment: .topLeading)
    }

    private func content(_ now: Date) -> some View {
        let t = now.timeIntervalSince(opened.start)
        let lt = opened.leftAt.map { now.timeIntervalSince($0) }
        let out = lt.map { 1 - phase($0, 0.3) } ?? 1            // everything but the gift fades as it leaves
        let g = opened.gift, go = NookLayout.go, s = opened.slot
        let friend = CafeFriend.of(g.from, store: store)

        // the gift rises from its spot (and goes back, or into the basket)
        let toSpot: [Double] = [Double(s.x - go.x), Double(s.y - go.y), Double(s.w / go.w), 1]
        var v = Keys([(0, toSpot), (1, [0, 0, 1, 1])]).at(Ease(0.3, 1.25, 0.5, 1)(phase(t, 0.56)))
        if let lt {
            switch opened.leaving {
            case .back:
                v = Keys([(0, [0, 0, 1, 1]), (1, toSpot)]).at(Ease(0.4, 0, 0.2, 1)(phase(lt, 0.38)))
            case .save:
                v = Self.intoBasket(lt)
            case .keep:
                if lt < 0.9 {
                    let up = Ease.easeOut(phase(lt, 0.35))
                    v = [0, -14 * up, 1 + 0.06 * up, 1]
                } else {
                    let b = Self.intoBasket(lt - 0.9)
                    v = [b[0], b[1] - 14 * (1 - phase(lt - 0.9, 0.2)), b[2] * 1.06, b[3]]
                }
            default: break
            }
        }

        let glowIn = Ease.ease(phase(t, 0.5, delay: 0.1))
        let breathe = t > 0.6 ? 0.03 * (1 - cos(2 * .pi * (t - 0.6) / 2.6)) : 0
        let sparkE = Ease(0.3, 1.6, 0.5, 1)(phase(t, 0.4, delay: 0.45))
        let noteE = Ease(0.3, 1.3, 0.5, 1)(phase(t, 0.55, delay: 0.3))
        let fold = lt.map { Ease.ease(phase($0, 0.3)) } ?? 0
        let buttonsIn = Ease.ease(phase(t, 0.3, delay: 0.55))

        return ZStack(alignment: .topLeading) {
            Color(red: 45 / 255, green: 28 / 255, blue: 16 / 255).opacity(0.46)
                .opacity(phase(t, 0.3) * out)
                .frame(width: 375, height: 812)
                .contentShape(Rectangle())
                .onTapGesture { model.putBack() }
            Circle()
                .fill(RadialGradient(stops: [.init(color: Color(red: 1, green: 240 / 255, blue: 190 / 255).opacity(0.95), location: 0),
                                             .init(color: Color(red: 1, green: 218 / 255, blue: 140 / 255).opacity(0.6), location: 0.45),
                                             .init(color: Color(red: 1, green: 200 / 255, blue: 110 / 255).opacity(0), location: 1)],
                                     center: .center, startRadius: 0, endRadius: 150))
                .frame(width: 300, height: 300)
                .scaleEffect((0.5 + 0.5 * glowIn) * (1 + breathe))
                .opacity(glowIn * out)
                .placed(37.5, 168, 300, 300)
                .allowsHitTesting(false)
            NookGiftArt(item: g.item, width: go.w, height: go.h)
                .shadow(color: Color(red: 50 / 255, green: 30 / 255, blue: 15 / 255).opacity(0.35), radius: 3, y: 8)
                .scaleEffect(v[2], anchor: .bottom)
                .offset(x: v[0], y: v[1])
                .opacity(v[3])
                .standing(go.x, go.y, go.w, go.h)
                .allowsHitTesting(false)
            GoSpark()
                .frame(width: 40, height: 34)
                .scaleEffect(0.3 + 0.7 * sparkE)
                .opacity(min(1, max(0, sparkE)) * out)
                .placed(go.x + 50, go.y - go.h - 6, 40, 34)
                .allowsHitTesting(false)
            if opened.leaving == .keep, let lt {
                ForEach(0..<3, id: \.self) { i in
                    let h = phase(lt, 0.9, delay: 0.1 + Double(i) * 0.18)
                    CafeHeart()
                        .frame(width: 22, height: 20)
                        .offset(y: -60 * Ease.easeOut(h))
                        .opacity(h <= 0 || h >= 1 ? 0 : (h < 0.2 ? h / 0.2 : 1 - (h - 0.2) / 0.8))
                        .position(x: 160 + CGFloat(i) * 28, y: 250 - CGFloat(i) * 8)
                }
                .allowsHitTesting(false)
            }
            noteCard(g, friend: friend)
                .opacity(min(1, max(0, noteE)) * (lt.map { 1 - phase($0, 0.25) } ?? 1))
                .scaleEffect(x: 1, y: (0.6 + 0.4 * noteE) * (1 - 0.4 * fold), anchor: .top)
                .rotation3DEffect(.degrees(-80 * (1 - noteE) - 70 * fold), axis: (1, 0, 0), anchor: .top, perspective: 0.5)
                .offset(x: 24, y: 388)
                .frame(width: 375, height: 812, alignment: .topLeading)
                .allowsHitTesting(false)
            buttons(g)
                .opacity(buttonsIn * out)
                .allowsHitTesting(opened.leaving == nil && t > 0.5)
            CafeBackArrow { model.putBack() }
                .opacity(out)
                .accessibilityLabel("Back to your gift nook")
        }
        .frame(width: 375, height: 812, alignment: .topLeading)
    }

    /// The arc into the basket: up and left a little, then down into it, shrinking.
    static func intoBasket(_ lt: Double) -> [Double] {
        let go = NookLayout.go
        return Keys([(0, [0, 0, 1, 1]), (0.35, [-80, -40, 0.8, 1]), (1, [Double(45 - go.x), Double(720 - go.y), 0.2, 0.7])])
            .at(Ease(0.45, 0, 0.55, 1)(phase(lt, 0.62)))
    }

    /// The giver's note on the paper card, with their face.
    private func noteCard(_ g: GiftRecord, friend: CafeFriend) -> some View {
        let text = g.note.isEmpty ? "A \(g.item.lowerName), just for you"
                                  : "“\(g.note)”".replacingOccurrences(of: " ♡", with: "\u{00A0}♡")
        return VStack(alignment: .leading, spacing: 8) {
            Text(text)
                .font(CF.note(20)).foregroundStyle(CF.ink)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
            Text("– \(friend.name)")
                .font(CF.font(13, .bold)).foregroundStyle(CF.soft)
        }
        .frame(width: 195, alignment: .leading)
        .padding(.leading, 102).padding(.trailing, 30).padding(.top, 24).padding(.bottom, 26)
        .frame(minHeight: 153)
        .background(CafeImage(name: "cf_paper").shadow(color: Color(red: 60 / 255, green: 38 / 255, blue: 20 / 255).opacity(0.3), radius: 1.5, y: 5))
        .overlay(alignment: .leading) {
            CafeFace(friend: friend, size: 60)
                .overlay(Circle().strokeBorder(CF.soft, lineWidth: 2.5))
                .padding(.leading, 28)
        }
        .accessibilityElement(children: .combine)
    }

    private func buttons(_ g: GiftRecord) -> some View {
        let main = g.item.kind == "flowers" ? "Keep it" : "Take a sip"
        return VStack(spacing: 12) {
            gbtn(main, main: true) { g.item.kind == "flowers" ? model.keep() : model.takeSip() }
            gbtn("Save for later", main: false) { model.save() }
        }
        .frame(width: 251)
        .position(x: 62 + 251 / 2, y: 590 + 54 + 6)
    }

    private func gbtn(_ title: String, main: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(CF.font(19)).foregroundStyle(main ? .white : CF.ink)
                .shadow(color: main ? Color(red: 40 / 255, green: 70 / 255, blue: 25 / 255).opacity(0.4) : .clear, radius: 0, y: 1)
                .frame(width: 251, height: 54)
                .background(Capsule().fill(main ? CF.sage : CF.cream)
                    .overlay(Capsule().fill(Color.black.opacity(0.08)).mask(VStack { Spacer(); Rectangle().frame(height: 4) }))
                    .cafeDrop(4, Color(red: 60 / 255, green: 38 / 255, blue: 20 / 255).opacity(0.35)))
                .overlay(Capsule().strokeBorder(CF.line, lineWidth: 2.5))
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(title)
    }
}

// MARK: - Taking a sip (sipMoment)

/// Everything else softens away to a warm close-up of you: you lift the drink, take three slow sips (little hearts
/// float up), "Ahh ♡", and set it down.
struct NookSipMoment: View {
    let sip: GiftNookModel.Sip
    let item: CafeGiftItem
    let me: String?

    static let length = 6.35

    var body: some View {
        TimelineView(.animation) { ctx in
            content(ctx.date.timeIntervalSince(sip.start))
        }
        .frame(width: 375, height: 812, alignment: .topLeading)
    }

    private func content(_ t: Double) -> some View {
        let fade = phase(t, 0.4) * (1 - phase(t, 0.42, delay: 5.9))
        let pop = Ease(0.3, 1.2, 0.5, 1)
        let meIn = pop(phase(t, 0.6)), itIn = pop(phase(t, 0.6, delay: 0.1))
        // the drink: lifted at 0.7 s, three sips, set down at 4.3 s
        var lift = Ease(0.4, 0, 0.2, 1)(phase(t, 0.62, delay: 0.7))
        var dy = -104 * lift, turn = -6 * lift
        for i in 0..<3 {
            let st = 1.5 + Double(i) * 0.9
            let x = phase(t, 0.76, delay: st)
            if x > 0 && x < 1 {
                let k = Keys([(0, [0]), (0.5, [1]), (1, [0])]).css(x, .easeInOut)[0]
                dy -= 8 * k
                turn -= 5 * k
            }
        }
        if t > 4.3 {
            lift = 1 - Ease(0.4, 0, 0.2, 1)(phase(t, 0.56, delay: 4.3))
            dy = -104 * lift
            turn = -6 * lift
        }
        let picture = me.flatMap { UIImage(named: $0) }
        let meW = 430 * (picture.map { $0.size.width / max($0.size.height, 1) } ?? 0.76)

        return ZStack(alignment: .topLeading) {
            RadialGradient(stops: [.init(color: Color(red: 1, green: 236 / 255, blue: 190 / 255).opacity(0.92), location: 0),
                                   .init(color: Color(red: 1, green: 214 / 255, blue: 150 / 255).opacity(0.82), location: 0.4),
                                   .init(color: Color(red: 70 / 255, green: 44 / 255, blue: 24 / 255).opacity(0.78), location: 0.78)],
                           center: UnitPoint(x: 0.5, y: 0.42), startRadius: 0, endRadius: 507)
                .frame(width: 375, height: 812)
                .contentShape(Rectangle())
                .onTapGesture {}
            if let me {
                CafeImage(name: me)
                    .frame(width: meW, height: 430)
                    .shadow(color: Color(red: 60 / 255, green: 38 / 255, blue: 20 / 255).opacity(0.25), radius: 5, y: 8)
                    .scaleEffect(0.86 + 0.14 * meIn)
                    .opacity(min(1, max(0, meIn)))
                    .placed(187.5 - meW / 2, 150, meW, 430)
            }
            NookGiftArt(item: item, width: 150, height: 190)
                .rotationEffect(.degrees(turn), anchor: UnitPoint(x: 0.5, y: 0.9))
                .offset(y: dy)
                .scaleEffect(0.86 + 0.14 * itIn, anchor: UnitPoint(x: 0.5, y: 0.9))
                .opacity(min(1, max(0, itIn)))
                .placed(112.5, 418, 150, 190)
            ForEach(0..<3, id: \.self) { i in
                let h = phase(t, 1.4, delay: 1.5 + Double(i) * 0.9 + 0.42)
                CafeHeart()
                    .frame(width: 30, height: 28)
                    .offset(y: -70 * Ease.easeOut(h))
                    .opacity(h <= 0 || h >= 1 ? 0 : (h < 0.15 ? h / 0.15 : 1 - (h - 0.15) / 0.85))
                    .placed(150 + CGFloat(i) * 36, 230 - CGFloat(i) * 10, 30, 28)
            }
            if t > 4.5 {
                CafeReact(text: "Ahh\u{00A0}♡")
                    .scaleEffect(20 / 13)
                    .position(x: 250, y: 250)
            }
            if t > 4.6 { CafeSpark(at: CGPoint(x: 187.5, y: 560)) }
        }
        .frame(width: 375, height: 812, alignment: .topLeading)
        .opacity(fade)
        .allowsHitTesting(t < 5.9)
    }
}

// MARK: - Little pictures

/// The sim's HEART (24 x 22): red with a brown outline.
struct CafeHeart: View {
    var body: some View {
        Canvas { ctx, size in
            ctx.scaleBy(x: size.width / 24, y: size.height / 22)
            var p = Path()
            p.move(to: CGPoint(x: 12, y: 20.5))
            p.addCurve(to: CGPoint(x: 1.5, y: 7.6), control1: CGPoint(x: 5, y: 15.6), control2: CGPoint(x: 1.5, y: 12))
            p.addCurve(to: CGPoint(x: 7, y: 2), control1: CGPoint(x: 1.5, y: 4.3), control2: CGPoint(x: 4, y: 2))
            p.addCurve(to: CGPoint(x: 12, y: 4.8), control1: CGPoint(x: 9, y: 2), control2: CGPoint(x: 10.8, y: 3.1))
            p.addCurve(to: CGPoint(x: 17, y: 2), control1: CGPoint(x: 13.2, y: 3.1), control2: CGPoint(x: 15, y: 2))
            p.addCurve(to: CGPoint(x: 22.5, y: 7.6), control1: CGPoint(x: 20, y: 2), control2: CGPoint(x: 22.5, y: 4.3))
            p.addCurve(to: CGPoint(x: 12, y: 20.5), control1: CGPoint(x: 22.5, y: 12), control2: CGPoint(x: 19, y: 15.6))
            p.closeSubpath()
            ctx.fill(p, with: .color(Color(hex: "#E5554A")))
            ctx.stroke(p, with: .color(CF.line), style: StrokeStyle(lineWidth: 1.8, lineJoin: .round))
        }
        .allowsHitTesting(false)
    }
}

/// The note parchment tucked by a gift with a note (the sim's NOTESVG, 24 x 21).
struct NoteParchment: View {
    var body: some View {
        Canvas { ctx, size in
            ctx.scaleBy(x: size.width / 24, y: size.height / 21)
            var paper = Path()
            paper.move(to: CGPoint(x: 3, y: 4.5)); paper.addLine(to: CGPoint(x: 20.5, y: 2.5))
            paper.addLine(to: CGPoint(x: 22, y: 17.5)); paper.addLine(to: CGPoint(x: 4.5, y: 19)); paper.closeSubpath()
            ctx.fill(paper, with: .color(Color(hex: "#F4E2BC")))
            ctx.stroke(paper, with: .color(CF.soft), style: StrokeStyle(lineWidth: 1.6, lineJoin: .round))
            var lines = Path()
            lines.move(to: CGPoint(x: 7.5, y: 8.5)); lines.addLine(to: CGPoint(x: 17, y: 7.5))
            lines.move(to: CGPoint(x: 8, y: 12)); lines.addLine(to: CGPoint(x: 17, y: 11))
            lines.move(to: CGPoint(x: 8.5, y: 15.5)); lines.addLine(to: CGPoint(x: 14, y: 14.9))
            ctx.stroke(lines, with: .color(Color(hex: "#B48C5C")), style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
            let pin = Path(ellipseIn: CGRect(x: 9.6, y: 1.2, width: 4.8, height: 4.8))
            ctx.fill(pin, with: .color(Color(hex: "#E0644F")))
            ctx.stroke(pin, with: .color(Color(hex: "#8A3B2E")), lineWidth: 0.9)
        }
        .allowsHitTesting(false)
    }
}

/// The opened gift's little spark (three cream strokes, 40 x 34).
private struct GoSpark: View {
    var body: some View {
        Canvas { ctx, size in
            ctx.scaleBy(x: size.width / 40, y: size.height / 34)
            var p = Path()
            p.move(to: CGPoint(x: 5, y: 31)); p.addLine(to: CGPoint(x: 13, y: 20))
            p.move(to: CGPoint(x: 17, y: 28)); p.addLine(to: CGPoint(x: 31, y: 19))
            p.move(to: CGPoint(x: 15, y: 12)); p.addLine(to: CGPoint(x: 20, y: 3))
            ctx.stroke(p, with: .color(CF.cream), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
        }
    }
}

/// The red count on your room's nook (the sim's .hbadge): bobs 4 px every 1.8 s.
struct NookCountBadge: View {
    let count: Int
    var body: some View {
        CafeLoop { clock in
            let bob = -4 * (0.5 - 0.5 * cos(2 * .pi * clock / 1.8))
            Text("\(count)")
                .font(CF.font(13)).foregroundStyle(.white)
                .padding(.horizontal, 6)
                .frame(minWidth: 24, minHeight: 24)
                .background(Capsule().fill(Color(hex: "#E0563B")).cafeDrop(2, CF.shadow))
                .overlay(Capsule().strokeBorder(CF.cream, lineWidth: 2))
                .fixedSize()
                .offset(y: bob)
        }
        .allowsHitTesting(false)
        .accessibilityLabel("\(count) \(count == 1 ? "gift" : "gifts") waiting")
    }
}

/// A cream bubble with a tail (the sim's .tapbub): "Lisa's gift nook".
struct NookTapBubble: View {
    let text: String
    var body: some View {
        CafeLoop { clock in
            let bob = -3 * (0.5 - 0.5 * cos(2 * .pi * clock / 2))
            VStack(spacing: -6) {
                Text(text)
                    .font(CF.font(12)).foregroundStyle(CF.ink)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 12).fill(CF.cream).cafeDrop(2, CF.line.opacity(0.2)))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(CF.line, lineWidth: 2))
                    .fixedSize()
                Rectangle().fill(CF.cream).frame(width: 10, height: 10)
                    .overlay(alignment: .bottomTrailing) {
                        ZStack(alignment: .bottomTrailing) {
                            Rectangle().fill(CF.line).frame(width: 10, height: 2)
                            Rectangle().fill(CF.line).frame(width: 2, height: 10)
                        }
                    }
                    .rotationEffect(.degrees(45))
            }
            .offset(y: bob)
        }
        .allowsHitTesting(false)
    }
}
