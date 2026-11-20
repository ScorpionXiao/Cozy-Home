import SwiftUI

// Taking a gift to a friend (Shannon, 19 Nov). The basket is shelved, but putting a gift in someone's nook should
// still feel like something you do. Right after you pick a friend and tap Give (the drinks hut's recipe card, or the
// greenhouse's friend sheet), the café gives way to that friend's gift nook up close: its glass doors swing open,
// the gifts already waiting there stand on the shelves, and the next free place glows. What you made waits at the
// bottom of the screen; drag it in. Let go over the nook: it settles into the glowing place with a hop, your face tag
// appears, hearts, the doors close, and you're back in the café. Let go anywhere else: it slides back. A finger shows
// the way if you haven't started after a moment.
//
// The gift is sent (HouseStore.sendGift) when it lands. The nook is the same glass-door cabinet as everyone's
// (NookLayout, NookDoors), on the 375 x 812 café board.

struct CafeDelivery: View {
    let item: CafeGiftItem
    let to: String
    /// When the nook starts opening (its doors open 0.3 s later, the gift rises from 0.25 s).
    let start: Date
    var landed: Date? = nil
    var leaving: Date? = nil
    /// In the café: the bark, the sign and the nook come in by themselves. In a friend's room the view zooms in on
    /// their nook (HouseView), so it's drawn without them and is there from the start.
    var arrive = true
    let onLand: () -> Void
    @EnvironmentObject var store: HouseStore

    @State private var drag: CGSize = .zero
    @State private var dragging = false
    @State private var dragged = false           // the finger hint stops once you've touched it
    @State private var landedAt: CGPoint?        // where it was let go (it glides into its place from there)

    /// Where what you made waits: its bottom centre, and the size it's drawn at.
    static let home = CGPoint(x: 187.5, y: 772)
    static let size = CGSize(width: 116, height: 150)

    var body: some View {
        let waiting = store.nookGifts(of: to).filter { $0.id != item.id && $0.item.id != item.id }
        let shown = Array(waiting.prefix(NookLayout.slots.count))
        let slotIndex = min(shown.count, NookLayout.slots.count - 1)
        let full = shown.count >= NookLayout.slots.count
        let slot = NookLayout.slots[slotIndex]
        TimelineView(.animation) { ctx in
            content(now: ctx.date, shown: full ? Array(shown.prefix(NookLayout.slots.count - 1)) : shown, slot: slot,
                    extra: max(0, waiting.count - (NookLayout.slots.count - 1)), full: full)
        }
        .frame(width: 375, height: 812, alignment: .topLeading)
        .contentShape(Rectangle())
        .coordinateSpace(name: "delivery")
        .accessibilityElement(children: .contain)
    }

    private var name: String { store.giftFriendName(to) }

    private func content(now: Date, shown: [GiftRecord], slot: NookLayout.Slot, extra: Int, full: Bool) -> some View {
        let t = now.timeIntervalSince(start)
        let lt = landed.map { now.timeIntervalSince($0) }
        let out = leaving.map { 1 - Ease.easeIn(phase(now.timeIntervalSince($0), 0.36)) } ?? 1
        let inP = arrive ? Ease(0.3, 1.25, 0.5, 1)(phase(t, 0.5)) : 1
        let box = NookLayout.box
        let near = nearness(slot)
        return ZStack(alignment: .topLeading) {
            if arrive {
                CafeImage(name: "cf_bg_tray").frame(width: 375, height: 812)
                    .opacity(Ease.ease(phase(t, 0.3)))
                CafeSign(title: "\(name)'s gift nook", subtitle: lt == nil ? "Put it in\u{00A0}♡" : "Waiting for \(name)\u{00A0}♡")
                    .opacity(Ease.ease(phase(t, 0.3, delay: 0.1)))
            }

            // the nook: it comes forward as you arrive
            ZStack(alignment: .topLeading) {
                CafeImage(name: "cf_nook_glass_cabinet")
                    .frame(width: box.width, height: box.height)
                    .shadow(color: Color(red: 60 / 255, green: 35 / 255, blue: 20 / 255).opacity(0.3), radius: 2.5, y: 6)
                    .placed(box.minX, box.minY, box.width, box.height)
                ForEach(Array(shown.enumerated()), id: \.element.id) { i, g in
                    let s = NookLayout.slots[i]
                    NookGiftArt(item: g.item, width: s.w, height: s.h, live: false).standing(s.x, s.y, s.w, s.h)
                    face(g.from, s)
                }
                if lt == nil { target(slot, near: near, t: t, full: full) }
                if extra > 0 {
                    Text("+\(extra) waiting")
                        .font(CF.font(13)).foregroundStyle(.white)
                        .padding(.horizontal, 10).frame(height: 24)
                        .background(Capsule().fill(Color(hex: "#E0563B")))
                        .overlay(Capsule().strokeBorder(CF.cream, lineWidth: 2))
                        .fixedSize()
                        .position(x: 187.5, y: box.maxY + 18)
                }
                if let lt { landedFace(slot, lt: lt) }
                NookDoors(openAt: start.addingTimeInterval(0.3 - NookDoors.openDelay),
                          closeAt: landed.map { $0.addingTimeInterval(0.7) })
                    .placed(box.minX, box.minY, box.width, box.height)
            }
            .frame(width: 375, height: 812, alignment: .topLeading)
            .scaleEffect(0.86 + 0.14 * inP, anchor: UnitPoint(x: 0.5, y: 0.38))
            .opacity(min(1, max(0, inP)))
            .allowsHitTesting(false)

            if lt == nil { hint(t: t) }
            gift(slot: slot, t: t, lt: lt)
            if let lt { hearts(slot, lt: lt) }
            if lt == nil && !dragged && t > 2.2 { finger(slot, t: t - 2.2) }
        }
        .frame(width: 375, height: 812, alignment: .topLeading)
        .opacity(out)
    }

    // MARK: The gift you carry

    /// It rises up from below as you arrive; follows your finger; glides into its place when you let go over the nook.
    private func gift(slot: NookLayout.Slot, t: Double, lt: Double?) -> some View {
        let w = Self.size.width, h = Self.size.height
        var base = CGPoint(x: Self.home.x + drag.width, y: Self.home.y + drag.height)
        var scale = dragging ? 1.06 : 1.0
        let rise = Ease(0.3, 1.3, 0.5, 1)(phase(t, 0.55, delay: 0.25))
        var dy = 140 * (1 - rise)
        if let lt, let from = landedAt {
            // into its place: an arc down onto the shelf, shrinking to the slot's size, then a little hop
            let p = Ease(0.33, 0.1, 0.25, 1)(phase(lt, 0.42))
            let to = CGPoint(x: slot.x, y: slot.y)
            let s = min(slot.w / w, slot.h / h)
            base = CGPoint(x: from.x + (to.x - from.x) * p, y: from.y + (to.y - from.y) * p - 40 * sin(.pi * p))
            scale = (dragging ? 1.06 : 1) + (s - 1) * p
            let hop = phase(lt, 0.3, delay: 0.42)
            dy = hop > 0 && hop < 1 ? -8 * sin(.pi * hop) : 0
        }
        let near = lt == nil ? nearness(slot) : 0
        let shown = lt == nil ? phase(t, 0.2, delay: 0.25) : 1      // fades in as it rises (it may start off screen)
        return ZStack {
            if lt == nil {
                // a soft glow under it while it waits for you
                Ellipse().fill(RadialGradient(colors: [Color(hex: "#FFE7A0").opacity(0.75), .clear], center: .center, startRadius: 0, endRadius: 70))
                    .frame(width: 150, height: 46)
                    .offset(y: h / 2 - 6)
                    .opacity(dragging ? 0.3 : 1)
            }
            NookGiftArt(item: item, width: w, height: h, live: false)
                .shadow(color: Color(red: 50 / 255, green: 30 / 255, blue: 15 / 255).opacity(dragging ? 0.35 : 0.2), radius: dragging ? 8 : 3, y: dragging ? 12 : 5)
                .rotationEffect(.degrees(dragging ? Double(drag.width) / 40 : 0), anchor: .bottom)
        }
        .frame(width: w, height: h)
        .opacity(shown)
        .scaleEffect(scale * (1 - 0.12 * near), anchor: .bottom)
        .position(x: base.x, y: base.y - h / 2 + dy)
        .contentShape(Rectangle())
        .gesture(dragGesture(slot), including: lt == nil ? .all : .none)
        .accessibilityElement()
        .accessibilityLabel("\(item.name), for \(name)")
        .accessibilityHint("Drag it into \(name)'s gift nook")
        .accessibilityAction(named: "Put it in \(name)'s gift nook") { land() }
    }

    private func dragGesture(_ slot: NookLayout.Slot) -> some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .named("delivery"))
            .onChanged { v in
                guard landed == nil else { return }
                if !dragging { dragging = true; dragged = true; Haptics.light(); Sound.play("deco_lift") }
                drag = v.translation
            }
            .onEnded { _ in
                guard landed == nil else { return }
                if nearness(slot) > 0.15 {
                    land()
                } else {
                    Sound.play("deco_return")
                    withAnimation(.spring(response: 0.42, dampingFraction: 0.72)) { drag = .zero; dragging = false }
                }
            }
    }

    private func land() {
        landedAt = CGPoint(x: Self.home.x + drag.width, y: Self.home.y + drag.height)
        dragging = false
        onLand()
    }

    /// 0 far away … 1 right over the free place (its bottom centre near the place, or anywhere over the nook's open
    /// front).
    private func nearness(_ slot: NookLayout.Slot) -> Double {
        guard dragging || drag != .zero else { return 0 }
        let p = CGPoint(x: Self.home.x + drag.width, y: Self.home.y + drag.height - Self.size.height * 0.35)
        let d = hypot(p.x - slot.x, p.y - (slot.y - slot.h / 2))
        let front = NookLayout.box.insetBy(dx: 30, dy: 50)
        let over = front.contains(p) ? 0.6 : 0
        return max(over, min(1, max(0, (170 - d) / 120)))
    }

    // MARK: The nook's pieces

    /// The free place: a soft golden glow and a dashed outline that breathes; brighter as the gift comes near.
    private func target(_ s: NookLayout.Slot, near: Double, t: Double, full: Bool) -> some View {
        let show = phase(t, 0.3, delay: 0.75)
        let breathe = 0.5 + 0.5 * sin(t * 2 * .pi / 1.6)
        return ZStack {
            Ellipse().fill(RadialGradient(colors: [Color(hex: "#FFE28A").opacity(0.85), .clear], center: .center, startRadius: 0, endRadius: s.w * 0.7))
                .frame(width: s.w * 1.4, height: s.h * 0.9)
                .opacity(0.45 + 0.25 * breathe + 0.3 * near)
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(Color(hex: "#FFF4D6"), style: StrokeStyle(lineWidth: 2.5, dash: [6, 5]))
                .frame(width: s.w - 6, height: s.h - 4)
                .opacity(0.7 + 0.3 * near)
            if !full {
                Image(systemName: "plus")
                    .font(.system(size: 18, weight: .heavy))
                    .foregroundStyle(Color(hex: "#FFF4D6"))
                    .opacity(0.9 * (1 - near))
            }
        }
        .scaleEffect(1 + 0.05 * breathe + 0.08 * near)
        .opacity(show)
        .position(x: s.x, y: s.y - s.h / 2)
    }

    /// A giver's little round face by their gift.
    private func face(_ from: String, _ s: NookLayout.Slot) -> some View {
        CafeFace(friend: CafeFriend.of(from, store: store), size: 26)
            .overlay(Circle().strokeBorder(CF.line, lineWidth: 2))
            .position(x: s.x + s.w / 2 - 7, y: s.y + 3)
    }

    /// Your face pops on next to it once it's in.
    private func landedFace(_ s: NookLayout.Slot, lt: Double) -> some View {
        let p = Ease(0.3, 1.6, 0.5, 1)(phase(lt, 0.3, delay: 0.5))
        return CafeFace(friend: CafeFriend.of(store.uid, store: store), size: 26)
            .overlay(Circle().strokeBorder(CF.line, lineWidth: 2))
            .scaleEffect(max(0.01, p))
            .opacity(min(1, max(0, p)))
            .position(x: s.x + s.w / 2 - 7, y: s.y + 3)
    }

    private func hearts(_ s: NookLayout.Slot, lt: Double) -> some View {
        ZStack {
            ForEach(0..<3, id: \.self) { i in
                let h = phase(lt, 0.9, delay: 0.45 + Double(i) * 0.15)
                CafeHeart()
                    .frame(width: 20, height: 18)
                    .offset(x: CGFloat(i - 1) * 22, y: -50 * Ease.easeOut(h))
                    .opacity(h <= 0 || h >= 1 ? 0 : (h < 0.2 ? h / 0.2 : 1 - (h - 0.2) / 0.8))
            }
            if lt > 0.42 { CafeSpark(at: CGPoint(x: 35, y: 35)).frame(width: 70, height: 70) }
        }
        .frame(width: 70, height: 70)
        .position(x: s.x, y: s.y - s.h * 0.75)
        .allowsHitTesting(false)
    }

    /// "Drag it into Lisa's nook", above the gift.
    private func hint(t: Double) -> some View {
        let p = phase(t, 0.3, delay: 0.7)
        return HStack(spacing: 6) {
            Image(systemName: "hand.draw.fill").font(.system(size: 13)).foregroundStyle(CF.soft)
            Text("Drag it into \(name)'s nook").font(CF.font(13.5)).foregroundStyle(CF.ink)
        }
        .padding(.horizontal, 13).frame(height: 30)
        .background(Capsule().fill(CF.cream).cafeDrop(3, CF.line.opacity(0.25)))
        .overlay(Capsule().strokeBorder(CF.line, lineWidth: 2))
        .fixedSize()
        .opacity(p * (dragging ? 0 : 1))
        .position(x: 187.5, y: Self.home.y - Self.size.height - 24)
        .allowsHitTesting(false)
        .animation(.easeOut(duration: 0.2), value: dragging)
    }

    /// A finger showing the way, from the gift up into the free place, every 2.4 s.
    private func finger(_ s: NookLayout.Slot, t: Double) -> some View {
        let c = t.truncatingRemainder(dividingBy: 2.4) / 2.4
        let p = Ease(0.45, 0, 0.3, 1)(phase(c, 0.55, delay: 0.15))
        let from = CGPoint(x: Self.home.x + 10, y: Self.home.y - 60), to = CGPoint(x: s.x + 10, y: s.y - s.h / 2)
        let op = c < 0.12 ? c / 0.12 : c > 0.8 ? max(0, 1 - (c - 0.8) / 0.12) : 1
        return Circle()
            .fill(Color.white.opacity(0.6))
            .overlay(Circle().strokeBorder(CF.line.opacity(0.35), lineWidth: 2))
            .frame(width: 40, height: 40)
            .scaleEffect(c < 0.15 ? 1.15 - c : 1)
            .position(x: from.x + (to.x - from.x) * p, y: from.y + (to.y - from.y) * p)
            .opacity(op)
            .allowsHitTesting(false)
    }
}

// MARK: - Carrying it to a friend's room (HouseView)

/// What you're taking to a friend, from the café's Give until it's in their nook.
struct CarriedGift: Equatable {
    let item: CafeGiftItem
    let to: String
}

/// Their nook up close while you put it in: when it started opening and when it landed.
struct NookDropState: Equatable {
    var start: Date
    var landed: Date? = nil
}

/// Over a friend's nook in their room while you carry something for them: a warm glow that breathes around it, and
/// "Tap to put it in" bobbing above.
struct NookCarryHighlight: View {
    let frame: CGRect
    let text: String
    var body: some View {
        CafeLoop { clock in
            let b = 0.5 + 0.5 * sin(clock * 2 * .pi / 1.4)
            let bob = -4 * (0.5 - 0.5 * cos(2 * .pi * clock / 1.8))
            ZStack {
                RoundedRectangle(cornerRadius: 16)
                    .fill(RadialGradient(colors: [Color(hex: "#FFE28A").opacity(0.55), .clear], center: .center,
                                         startRadius: 0, endRadius: max(frame.width, frame.height) * 0.8))
                    .frame(width: frame.width * 1.7, height: frame.height * 1.5)
                    .opacity(0.6 + 0.4 * b)
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(Color(hex: "#FFD25A"), lineWidth: 3)
                    .shadow(color: Color(hex: "#FFD25A").opacity(0.9), radius: 6 + 4 * b)
                    .frame(width: frame.width + 14, height: frame.height + 14)
                    .scaleEffect(1 + 0.04 * b)
                VStack(spacing: -6) {
                    Text(text)
                        .font(CF.font(12.5)).foregroundStyle(CF.ink)
                        .padding(.horizontal, 11).padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 12).fill(CF.cream).cafeDrop(2, CF.line.opacity(0.2)))
                        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(CF.line, lineWidth: 2))
                        .fixedSize()
                    Image(systemName: "arrowtriangle.down.fill")
                        .font(.system(size: 12)).foregroundStyle(CF.line)
                }
                .offset(y: -frame.height / 2 - 30 + bob)
            }
            .position(x: frame.midX, y: frame.midY)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// At the bottom of the room while you carry it: what it is and who it's for. Tap it to go to their room.
struct NookCarryChip: View {
    let item: CafeGiftItem
    let name: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                NookGiftArt(item: item, width: 30, height: 38, live: false)
                    .frame(width: 30, height: 38)
                VStack(alignment: .leading, spacing: 0) {
                    Text("For \(name)").font(CF.font(13)).foregroundStyle(CF.ink)
                    Text("Put it in their gift nook").font(CF.font(10.5, .bold)).foregroundStyle(CF.soft)
                }
            }
            .padding(.leading, 8).padding(.trailing, 14).padding(.vertical, 6)
            .background(Capsule().fill(CF.cream).cafeDrop(3, CF.line.opacity(0.25)))
            .overlay(Capsule().strokeBorder(CF.line, lineWidth: 2))
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("Your \(item.lowerName) for \(name). Put it in their gift nook")
    }
}

/// A friend's nook up close while you put something in it: the room zooms in on it like your own nook (HouseView), the
/// bark fades in behind, and CafeDelivery (drawn without its own arrival) is the nook, the gift and the drag.
struct NookDropView: View {
    let carried: CarriedGift
    let drop: NookDropState
    let zoom: NookZoom
    let t: Double
    let onLand: () -> Void
    @EnvironmentObject var store: HouseStore

    var body: some View {
        let closing = zoom.closing
        let backFade: (Double) -> Double = closing ? { min(1, max(0, ($0 - 0.45) / 0.55)) } : { min(1, max(0, ($0 - 0.4) / 0.6)) }
        let name = store.giftFriendName(carried.to)
        ZStack {
            CafeBoard {
                CafeImage(name: "cf_bg_tray").frame(width: 375, height: 812)
            }
            .contentShape(Rectangle())
            .onTapGesture {}
            .modifier(NookZoomEffect(t: t, s: 1, anchor: .center, fade: backFade))

            CafeBoard(backdrop: false) {
                CafeDelivery(item: carried.item, to: carried.to, start: drop.start, landed: drop.landed, arrive: false, onLand: onLand)
            }
            .modifier(NookZoomEffect(t: t, s: zoom.s, base: -1, anchor: zoom.anchor, fade: closing ? backFade : nil))

            CafeBoard(backdrop: false) {
                CafeSign(title: "\(name)'s gift nook", subtitle: drop.landed == nil ? "Put it in\u{00A0}♡" : "Waiting for \(name)\u{00A0}♡")
            }
            .modifier(NookZoomEffect(t: t, s: 1, anchor: .center, fade: backFade))
            .allowsHitTesting(false)
        }
        .ignoresSafeArea()
        .allowsHitTesting(!closing)
        .accessibilityAddTraits(.isModal)
    }
}
