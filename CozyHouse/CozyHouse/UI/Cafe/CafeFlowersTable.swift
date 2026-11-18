import SwiftUI

/// The greenhouse's bouquet table (the sim's `S.screen = 'flowers'`): two tiers of buckets with price tags, the
/// bouquet in its kraft paper on the honey-wood table, the note card, Start again and Wrap. No character here.
struct CafeFlowersTable: View {
    @ObservedObject var fl: CafeFlowersModel

    var body: some View {
        ZStack(alignment: .topLeading) {
            background.zIndex(0)
            ForEach(FL.station, id: \.k) { c in
                bucket(c).zIndex(6)
                PriceTag(k: c.k) { fl.addStem(c.k, from: CGRect(x: c.tag.x - 20, y: c.tag.y - 12, width: 40, height: 24)) }
                    .position(c.tag)
                    .accessibilityHidden(true)
                    .zIndex(7)
            }
            if fl.note.isEmpty {
                tableCard.zIndex(9)
                CafeTapBubble(text: "Add a note?")
                    .frame(width: 200, height: 60, alignment: .bottom)
                    .position(x: 306, y: 526 - 30)
                    .zIndex(9)
            }
            FlowersBouquet(fl: fl).zIndex(10)
            mainButton.zIndex(15)
            clearButton.zIndex(20)
        }
        .frame(width: 375, height: 812, alignment: .topLeading)
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) { FLHit.preload() }
        }
    }

    private var background: some View {
        let name = CafeData.shared.background("flowers")
        let aspect = UIImage(named: name).map { $0.size.height / max($0.size.width, 1) } ?? 1627.0 / 750
        return CafeImage(name: name)
            .frame(width: 375, height: 375 * aspect)
            .frame(width: 375, height: 812, alignment: .topLeading)
            .clipped()
            .allowsHitTesting(false)
    }

    /// A bucket's tap area (invisible; cream while pressed).
    private func bucket(_ c: FL.Column) -> some View {
        let box = c.box
        return Button { fl.addStem(c.k, from: box) } label: { Color.clear }
            .buttonStyle(BucketStyle())
            .accessibilityLabel("\(FL.names[c.k] ?? c.k), \(FL.price[c.k] ?? 0) coins")
            .placed(box.minX, box.minY, box.width, box.height)
    }

    /// The blank card lying on the table until you write a note: centre (306, 560), 70 x 50, turned −9°.
    private var tableCard: some View {
        Button { Sound.play("ui_pop"); fl.noteFor = .table } label: {
            Canvas { ctx, size in
                var p = Path()
                p.move(to: CGPoint(x: 12, y: 17)); p.addLine(to: CGPoint(x: 56, y: 17))
                p.move(to: CGPoint(x: 12, y: 26)); p.addLine(to: CGPoint(x: 48, y: 26))
                p.move(to: CGPoint(x: 12, y: 35)); p.addLine(to: CGPoint(x: 38, y: 35))
                ctx.stroke(p, with: .color(Color(hex: "#C9A77C")), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            }
            .frame(width: 70, height: 50)
            .background(
                RoundedRectangle(cornerRadius: 4).fill(Color(hex: "#F6E7C8"))
                    .overlay(RoundedRectangle(cornerRadius: 4).inset(by: 1.5).strokeBorder(Color(hex: "#FBF2DE"), lineWidth: 3))
                    .cafeDrop(3, CF.line.opacity(0.22))
            )
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(CF.soft, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Add a note")
        .rotationEffect(.degrees(-9))
        .position(x: 306, y: 560)
    }

    /// Start again: (309, 672), 54 x 54, the ↺ icon.
    private var clearButton: some View {
        Button { fl.clear() } label: {
            ClearIcon()
                .frame(width: 30, height: 30)
                .frame(width: 54, height: 54)
                .background(RoundedRectangle(cornerRadius: 16).fill(CF.cream).cafeDrop(3, CF.line.opacity(0.25)))
                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(CF.line, lineWidth: 2.5))
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("Start again")
        .placed(309, 672, 54, 54)
    }

    /// Wrap ◎{total} (white), or greyed "Tap a bucket to add a flower" while the table is empty: (80, 675), 215 x 48.
    private var mainButton: some View {
        let on = !fl.arr.isEmpty
        return Button { fl.wrapIt() } label: {
            Group {
                if on {
                    HStack(spacing: 0) {
                        Text("Wrap ")
                        GoldCoin().frame(width: 22, height: 22).padding(.leading, 2).padding(.trailing, -1)
                        Text("\(fl.total)")
                    }
                    .font(CF.font(18))
                    .foregroundStyle(CF.ink)
                } else {
                    Text("Tap a bucket to add a flower")
                        .font(CF.font(16.5))
                        .foregroundStyle(CF.soft)
                        .multilineTextAlignment(.center)
                        .lineSpacing(-1.5)
                        .padding(.horizontal, 12)
                }
            }
            .frame(width: 215, height: 48)
            .background(
                Capsule().fill(on ? Color.white : Color(hex: "#E4C9A8"))
                    .overlay(Capsule().subtracting(Capsule().offset(y: -3)).fill(on ? CF.line.opacity(0.12) : Color.black.opacity(0.06)))
                    .clipShape(Capsule())
                    .cafeDrop(on ? 3 : 0, CF.line.opacity(0.3))
            )
            .overlay(Capsule().strokeBorder(CF.line, lineWidth: 2.5))
        }
        .buttonStyle(PressStyle())
        .allowsHitTesting(on)
        .accessibilityLabel(on ? "Wrap, \(fl.total) coins" : "Tap a bucket to add a flower")
        .placed(80, 675, 215, 48)
    }
}

/// The bouquet on the table (#bq): drawn at ×0.48 with the paper's bottom centre at (187.5, 614.9). A finger on a
/// flower picks it (the topmost visible pixel; the paper's front flaps block); drag to move it, tap it to bring it to
/// the front, pull it way up to put it back. The note hangs from it once written.
private struct FlowersBouquet: View {
    @ObservedObject var fl: CafeFlowersModel

    var body: some View {
        let L = fl.layers, o = FL.origin
        let rects = L.map { FL.rect($0, k: FL.bk, ox: 0, oy: 0).offsetBy(dx: o.x, dy: o.y) }
        ZStack(alignment: .topLeading) {
            CafeClock(start: fl.fly?.start, length: 0.64) { t in
                ZStack(alignment: .topLeading) {
                    ForEach(Array(L.enumerated()), id: \.element.id) { n, l in
                        layer(l, rects[n], t: t)
                    }
                }
                .frame(width: 375, height: 812, alignment: .topLeading)
            }
            .allowsHitTesting(false)
            // the stems' boxes take the finger (like the sim's .stm pictures); what it picks is by pixel
            Color.clear
                .frame(width: 375, height: 812)
                .contentShape(StemBoxes(boxes: zip(L, rects).filter { $0.0.isStem }.map { ($0.1, $0.0) }))
                .gesture(
                    DragGesture(minimumDistance: 0, coordinateSpace: .local)
                        .onChanged { v in fl.dragChanged(start: v.startLocation, at: v.location) }
                        .onEnded { _ in fl.dragEnded() }
                )
                .accessibilityElement()
                .accessibilityLabel(fl.arr.isEmpty ? "The paper, waiting for flowers" : "Your bouquet: " + fl.arr.map { FL.names[$0.s] ?? $0.s }.joined(separator: ", "))
            if !fl.note.isEmpty { hangingCard(o) }
        }
        .frame(width: 375, height: 812, alignment: .topLeading)
    }

    /// One picture; the newest stem flies in from its bucket (an arc, 620 ms) and its slice fades in at the end.
    @ViewBuilder
    private func layer(_ l: FLLayer, _ r: CGRect, t: Double) -> some View {
        if let f = fl.fly, t.isFinite, l.stem == f.index {
            // its rest box's centre (turned about its origin), and the bucket it comes from
            let p = CGPoint(x: r.minX + l.ox * r.width, y: r.minY + l.oy * r.height)
            let a = l.r * .pi / 180, cx = r.midX - p.x, cy = r.midY - p.y
            let c = CGPoint(x: p.x + cx * cos(a) - cy * sin(a), y: p.y + cx * sin(a) + cy * cos(a))
            let dx = f.from.x - c.x, dy = f.from.y - c.y
            let v = Keys([(0, [dx, dy, 0.45, 0.5]), (0.5, [dx * 0.45, dy * 0.45 - 46, 0.82, 1]), (1, [0, 0, 1, 1])])
                .at(Ease(0.45, 0.05, 0.3, 1)(phase(t, 0.62)))
            FLLayerImage(layer: l, rect: r, lifted: l.stem == fl.hold, scale: v[2], offset: CGSize(width: v[0], height: v[1]), fade: v[3])
        } else if let f = fl.fly, t.isFinite, l.of == f.index {
            FLLayerImage(layer: l, rect: r, fade: Keys([(0, [0]), (0.72, [0]), (1, [1])]).at(phase(t, 0.62))[0])
        } else {
            FLLayerImage(layer: l, rect: r, lifted: l.stem != nil && l.stem == fl.hold)
        }
    }

    /// The note hanging from the bouquet: top-left (18, −58) from its origin, 78 wide, turned 7°, on a string.
    /// (Tappable: the sim's toast says "Tap the card to change it", but its card had pointer-events: none.)
    private func hangingCard(_ o: CGPoint) -> some View {
        Button { Sound.play("ui_pop"); fl.noteFor = .table } label: {
            CafeKraftCard(text: fl.note, width: 78, size: 10)
                .overlay(alignment: .topLeading) {
                    Rectangle().fill(CF.soft).frame(width: 16, height: 1.5)
                        .rotationEffect(.degrees(-20))
                        .offset(x: -12.5, y: 7.5)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Note: \(fl.note). Tap to change it")
        .rotationEffect(.degrees(7))
        .offset(x: o.x + 18, y: o.y - 58)
    }
}

/// The union of the stems' turned picture boxes (where a finger can start a drag).
private struct StemBoxes: Shape {
    let boxes: [(CGRect, FLLayer)]
    func path(in _: CGRect) -> Path {
        var p = Path()
        for (r, l) in boxes {
            let o = CGPoint(x: r.minX + l.ox * r.width, y: r.minY + l.oy * r.height)
            let t = CGAffineTransform(translationX: o.x, y: o.y).rotated(by: l.r * .pi / 180).translatedBy(x: -o.x, y: -o.y)
            p.addPath(Path(r), transform: t)
        }
        return p
    }
}

/// The bucket's pressed look: rgba(255,248,236,.4) over its box, radius 14.
private struct BucketStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(RoundedRectangle(cornerRadius: 14).fill(Color(red: 1, green: 248 / 255, blue: 236 / 255).opacity(configuration.isPressed ? 0.4 : 0)))
            .contentShape(RoundedRectangle(cornerRadius: 14))
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// A bucket's price tag: ◎ and the price on cream; the rare flowers' tags are gold with a ✦.
private struct PriceTag: View {
    let k: String
    let action: () -> Void
    var body: some View {
        let rare = FL.rare.contains(k)
        HStack(spacing: 1) {
            if rare {
                Text("✦").font(.system(size: 10)).foregroundStyle(Color(hex: "#9A6B1E")).padding(.leading, 3).padding(.trailing, 1)
            }
            GoldCoin().frame(width: 18, height: 18)
            Text("\(FL.price[k] ?? 0)").font(CF.font(11.5)).foregroundStyle(CF.ink)
        }
        .padding(.leading, 2).padding(.trailing, 6).padding(.vertical, 1)
        .frame(height: 24)
        .background(
            RoundedRectangle(cornerRadius: 9)
                .fill(rare ? AnyShapeStyle(LinearGradient(colors: [Color(hex: "#FFF1C2"), Color(hex: "#F5CF6A")], startPoint: .top, endPoint: .bottom))
                           : AnyShapeStyle(CF.cream))
                .cafeDrop(2, CF.line.opacity(0.25))
        )
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(rare ? Color(hex: "#8A5A1E") : CF.line, lineWidth: 2))
        .fixedSize()
        .contentShape(Rectangle())
        .onTapGesture(perform: action)
        .accessibilityHidden(true)
    }
}

/// The ↺ on Start again (the sim's 32 x 32 SVG: `M9 12a8 8 0 1 1-1 8` and `M5 8v6h6`, ink, 2.6 round).
private struct ClearIcon: View {
    var body: some View {
        Canvas { ctx, size in
            let k = size.width / 32
            ctx.scaleBy(x: k, y: k)
            var p = Path()
            // the arc from (9, 12) round to (8, 20): centre (15.36, 16.86), radius 8, the long way, clockwise
            p.addArc(center: CGPoint(x: 15.357, y: 16.857), radius: 8, startAngle: .radians(atan2(12 - 16.857, 9 - 15.357)),
                     endAngle: .radians(atan2(20 - 16.857, 8 - 15.357)), clockwise: false)
            p.move(to: CGPoint(x: 5, y: 8)); p.addLine(to: CGPoint(x: 5, y: 14)); p.addLine(to: CGPoint(x: 11, y: 14))
            ctx.stroke(p, with: .color(CF.ink), style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
        }
    }
}

/// A cream speech bubble with a tail (the sim's `.tapbub` / `.nbub`), bobbing 4 px every 2 s. Put its bottom (the
/// box's, not the tail's) where it points from.
struct CafeTapBubble: View {
    let text: String
    var body: some View {
        CafeLoop { clock in
            let p = clock.truncatingRemainder(dividingBy: 2) / 2
            Text(text)
                .font(CF.font(12)).foregroundStyle(CF.ink)
                .lineLimit(1)
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 12).fill(CF.cream).cafeDrop(2, CF.line.opacity(0.2)))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(CF.line, lineWidth: 2))
                .overlay(alignment: .bottom) { BubbleTail().frame(width: 16, height: 10).offset(y: 8.5) }
                .fixedSize()
                .offset(y: Keys([(0, [0]), (0.5, [-4]), (1, [0])]).css(p, .easeInOut)[0])
        }
        .allowsHitTesting(false)
    }
}

/// The bubble's tail: a cream point with its two lower edges outlined.
private struct BubbleTail: View {
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            var fill = Path()
            fill.move(to: CGPoint(x: w / 2 - 7, y: 0)); fill.addLine(to: CGPoint(x: w / 2, y: h - 1.5)); fill.addLine(to: CGPoint(x: w / 2 + 7, y: 0))
            fill.closeSubpath()
            ctx.fill(fill, with: .color(CF.cream))
            var edge = Path()
            edge.move(to: CGPoint(x: w / 2 - 7, y: 1)); edge.addLine(to: CGPoint(x: w / 2, y: h - 1.5)); edge.addLine(to: CGPoint(x: w / 2 + 7, y: 1))
            ctx.stroke(edge, with: .color(CF.line), style: StrokeStyle(lineWidth: 2, lineCap: .butt, lineJoin: .miter))
        }
        .offset(y: -1)
    }
}

// MARK: - Over the table: the basket, the finished bouquet board, the friend sheet, the note

struct CafeFlowersOverlay: View {
    @ObservedObject var fl: CafeFlowersModel
    @ObservedObject var model: CafeModel

    var body: some View {
        ZStack(alignment: .topLeading) {
            CafeBasket(count: model.bag.count, bounce: model.basketBounce) { model.basketTapped() }
            if let r = fl.reveal { BouquetBoard(fl: fl, reveal: r) }
            if fl.giving != nil { FriendSheet(fl: fl) }
            if let target = fl.noteFor {
                CafeNoteModal(note: target == .table ? fl.note : (fl.giving?.note ?? "")) { text in fl.setNote(text, for: target) }
            }
        }
        .frame(width: 375, height: 812, alignment: .topLeading)
    }
}

/// The finished bouquet on a honey-wood board (the sim's showBouquet, #reveal): it lifts off the table and lands
/// bigger on the board, with Keep and Give underneath.
private struct BouquetBoard: View {
    @ObservedObject var fl: CafeFlowersModel
    let reveal: CafeFlowersModel.Reveal

    static let art = CGRect(x: 72.5, y: 246, width: 230, height: 250)

    var body: some View {
        TimelineView(.animation(paused: !running(Date()))) { _ in
            content(Date())
        }
        .frame(width: 375, height: 812, alignment: .topLeading)
    }

    private func running(_ now: Date) -> Bool {
        if now.timeIntervalSince(reveal.start) < 0.8 { return true }
        if let k = reveal.keeping, now.timeIntervalSince(k) < 0.45 { return true }
        if let c = reveal.closing, now.timeIntervalSince(c) < 0.25 { return true }
        return false
    }

    private func content(_ now: Date) -> some View {
        let t = now.timeIntervalSince(reveal.start)
        let close = reveal.closing.map { 1 - Ease.easeIn(phase(now.timeIntervalSince($0), 0.2)) } ?? 1
        let cardIn = Ease(0.3, 1.4, 0.5, 1)(phase(t, 0.34, delay: 0.1))
        return ZStack(alignment: .topLeading) {
            Color(red: 45 / 255, green: 28 / 255, blue: 16 / 255).opacity(0.46)
                .opacity(Ease.ease(phase(t, 0.25)))
                .frame(width: 375, height: 812)
                .contentShape(Rectangle())
                .onTapGesture {}
            board
                .scaleEffect(0.9 + 0.1 * cardIn)
                .opacity(min(1, max(0, cardIn)))
                .placed(37, 200, 301, 392)
            art(t, now)
        }
        .frame(width: 375, height: 812, alignment: .topLeading)
        .opacity(close)
    }

    /// The board: planks, a soft light, the name plaque, the glow behind the bouquet, Keep and Give.
    private var board: some View {
        let item = reveal.item
        return ZStack(alignment: .topLeading) {
            WoodBoard()
            EllipticalGradient(stops: [.init(color: Color(red: 1, green: 244 / 255, blue: 220 / 255).opacity(0.9), location: 0),
                                       .init(color: Color(red: 1, green: 244 / 255, blue: 220 / 255).opacity(0.45), location: 0.6),
                                       .init(color: Color(red: 1, green: 244 / 255, blue: 220 / 255).opacity(0), location: 1)],
                               center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
                .frame(width: 259, height: 268)
                .offset(x: 21, y: 47)
                .allowsHitTesting(false)
            HStack(spacing: 14) {
                CafeRoundButton(title: "Keep") { fl.keep() }
                CafeRoundButton(title: "Give") { fl.giveTapped() }
            }
            .frame(width: 301)
            .offset(y: 392 - 3 - 20 - 46)
            VStack(spacing: 1) {
                Text(item.name).font(CF.font(18)).foregroundStyle(CF.ink)
                HStack(spacing: 2) {
                    Text("Made by you ·")
                    GoldCoin().frame(width: 17, height: 17)
                    Text("\(item.cost)")
                }
                .font(CF.font(12, .bold)).foregroundStyle(CF.soft)
            }
            .lineLimit(1)
            .padding(.horizontal, 22).padding(.top, 7).padding(.bottom, 8)
            .background(
                RoundedRectangle(cornerRadius: 14)
                    .fill(LinearGradient(colors: [Color(hex: "#FFF6E3"), Color(hex: "#F6E3C2")], startPoint: .top, endPoint: .bottom))
                    .cafeDrop(3, CF.line.opacity(0.3))
            )
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(CF.line, lineWidth: 2.5))
            .fixedSize()
            .frame(width: 301)
            .offset(y: 3 - 22)
            .accessibilityElement(children: .combine)
        }
        .frame(width: 301, height: 392, alignment: .topLeading)
    }

    /// The bouquet: flies from the table (720 ms), and into the basket on Keep (420 ms).
    private func art(_ t: Double, _ now: Date) -> some View {
        let a = Self.art
        var v: [Double] = [0, 0, 1, 1]
        if let f = reveal.from {
            let dx = f.midX - a.midX, dy = f.midY - a.midY, sc = max(0.3, f.height / a.height)
            let k = Keys([(0, [dx, dy, sc]), (0.78, [0, -14, 1.05]), (1, [0, 0, 1])]).at(Ease(0.33, 0.1, 0.2, 1)(phase(t, 0.72)))
            v = [k[0], k[1], k[2], 1]
        }
        if let kept = reveal.keeping {
            let b = CafeBasket.centre
            let p = Ease(0.5, 0, 0.8, 0.4)(phase(now.timeIntervalSince(kept), 0.42))
            v = [(b.x - a.midX) * p, (b.y - a.midY) * p, 1 - 0.88 * p, 1 - 0.6 * p]
        }
        let item = reveal.item
        return ZStack(alignment: .topLeading) {
            CafeBouquetView(look: item.look, width: a.width, height: a.height)
            if !item.note.isEmpty {
                CafeKraftCard(text: item.note, width: 92, size: 11.5, padding: EdgeInsets(top: 6, leading: 7, bottom: 7, trailing: 7))
                    .rotationEffect(.degrees(7))
                    .offset(x: 160, y: 168)
            }
        }
        .frame(width: a.width, height: a.height, alignment: .topLeading)
        .scaleEffect(v[2])
        .offset(x: v[0], y: v[1])
        .opacity(v[3])
        .placed(a.minX, a.minY, a.width, a.height)
        .allowsHitTesting(false)
    }
}

/// The board's honey-wood planks (a 2 px line every 50 px), a soft light at the top left, two inner frames, a dark
/// outline and a drop below (the sim's .rv-card).
private struct WoodBoard: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24)
        ZStack {
            shape.fill(Color(hex: "#DFA764"))
            Canvas { ctx, size in
                var y = 3 + 47.0
                while y < size.height {
                    ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 2)), with: .color(Color(hex: "#C68A4E")))
                    y += 50
                }
            }
            GeometryReader { g in
                EllipticalGradient(stops: [.init(color: Color(red: 1, green: 236 / 255, blue: 196 / 255).opacity(0.35), location: 0),
                                           .init(color: Color(red: 1, green: 236 / 255, blue: 196 / 255).opacity(0), location: 0.6)],
                                   center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
                    .frame(width: (g.size.width - 6) * 2.4, height: (g.size.height - 6) * 1.2)
                    .position(x: 3 + (g.size.width - 6) * 0.3, y: 3 + (g.size.height - 6) * 0.2)
            }
        }
        .clipShape(shape)
        .overlay(RoundedRectangle(cornerRadius: 21).inset(by: 3).strokeBorder(CF.line.opacity(0.25), lineWidth: 7).padding(-3).padding(3))
        .overlay(RoundedRectangle(cornerRadius: 21).strokeBorder(Color(red: 1, green: 222 / 255, blue: 165 / 255).opacity(0.5), lineWidth: 5).padding(3))
        .overlay(shape.strokeBorder(CF.line, lineWidth: 3))
        .background(shape.fill(Color(red: 60 / 255, green: 38 / 255, blue: 20 / 255).opacity(0.32)).offset(y: 10))
        .allowsHitTesting(false)
    }
}

/// A cream rounded button (the sim's `.rbtn`): 116 x 46 at least, 800 17.
struct CafeRoundButton: View {
    let title: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(CF.font(17)).foregroundStyle(CF.ink)
                .frame(minWidth: 116, minHeight: 46)
                .background(Capsule().fill(CF.cream).cafeDrop(3, Color(red: 60 / 255, green: 38 / 255, blue: 20 / 255).opacity(0.35)))
                .overlay(Capsule().strokeBorder(CF.line, lineWidth: 2.5))
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(title)
    }
}

/// "Give it to a friend" (the sim's pickFriend sheet): a card per friend in your treehouse; tap one and the bouquet
/// goes to them, with its note (add or change it here).
private struct FriendSheet: View {
    @ObservedObject var fl: CafeFlowersModel
    @EnvironmentObject var store: HouseStore

    @State private var height: CGFloat = 260

    var body: some View {
        let friends = CafeFriend.all(store)
        TimelineView(.animation(paused: !running(Date()))) { _ in
            let p = progress(Date())
            ZStack(alignment: .bottom) {
                Color(red: 40 / 255, green: 30 / 255, blue: 20 / 255).opacity(0.32 * p.scrim)
                    .frame(width: 375, height: 812)
                    .contentShape(Rectangle())
                    .onTapGesture { fl.closeSheet() }
                    .accessibilityLabel("Close")
                sheet(friends)
                    .background(GeometryReader { g in Color.clear.onAppear { height = g.size.height } })
                    .offset(y: 1.05 * height * p.down)
            }
            .frame(width: 375, height: 812)
        }
    }

    private func running(_ now: Date) -> Bool {
        if let a = fl.sheetAt, now.timeIntervalSince(a) < 0.35 { return true }
        if let c = fl.sheetClosing, now.timeIntervalSince(c) < 0.35 { return true }
        return false
    }

    /// translateY(105%) → 0 in 300 ms cubic-bezier(.3, 1.15, .5, 1) (and back), the scrim fading in 200 ms.
    private func progress(_ now: Date) -> (down: Double, scrim: Double) {
        let curve = Ease(0.3, 1.15, 0.5, 1)
        if let c = fl.sheetClosing {
            let t = now.timeIntervalSince(c)
            return (curve(phase(t, 0.3)), 1 - Ease.ease(phase(t, 0.2)))
        }
        let t = fl.sheetAt.map { now.timeIntervalSince($0) } ?? 1
        return (1 - curve(phase(t, 0.3)), Ease.ease(phase(t, 0.2)))
    }

    private func sheet(_ friends: [CafeFriend]) -> some View {
        VStack(spacing: 0) {
            Capsule().fill(Color(hex: "#D9C6A8")).frame(width: 42, height: 5).padding(.bottom, 10)
            Text("Give it to a friend").font(CF.font(19)).foregroundStyle(CF.ink)
            if friends.isEmpty {
                Text("No one else lives in your treehouse yet. Invite a friend, and you can give them flowers ♡")
                    .font(CF.font(12.5, .bold)).foregroundStyle(CF.soft)
                    .multilineTextAlignment(.center).lineSpacing(1.5)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 3).padding(.bottom, 10)
            } else {
                Text("Take it to their deck and leave it in their gift nook. They'll find it when they come home.")
                    .font(CF.font(12.5, .bold)).foregroundStyle(CF.soft)
                    .multilineTextAlignment(.center).lineSpacing(1.5)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 3).padding(.bottom, 10)
                HStack(spacing: 10) {
                    ForEach(friends) { f in friendCard(f) }
                }
                .padding(.top, 6).padding(.bottom, 12)
                noteLine
            }
        }
        .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 30)
        .frame(width: 375)
        .background(UnevenRoundedRectangle(topLeadingRadius: 26, topTrailingRadius: 26).fill(CF.sheet))
        .overlay(SheetEdge().stroke(CF.line, lineWidth: 2.5))
    }

    private func friendCard(_ f: CafeFriend) -> some View {
        Button { fl.give(to: f.id) } label: {
            VStack(spacing: 3) {
                CafeFace(friend: f, size: 44, fill: Color(hex: "#FBE8BE"))
                    .overlay(Circle().strokeBorder(CF.line, lineWidth: 2))
                Text(f.name).font(CF.font(13)).foregroundStyle(CF.ink).lineLimit(1)
            }
            .padding(.horizontal, 4).padding(.top, 6).padding(.bottom, 7)
            .frame(width: 88)
            .background(RoundedRectangle(cornerRadius: 16).fill(.white))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color(hex: "#E3C79A"), lineWidth: 2.5))
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("Give it to \(f.name)")
    }

    /// The bouquet's note: written at the table, or added here.
    private var noteLine: some View {
        let note = fl.giving?.note ?? "", has = !note.isEmpty
        return Button { Sound.play("ui_pop"); fl.noteFor = .gift } label: {
            Text(has ? "✎ “\(note)”" : "✎ Add a note")
                .font(CF.note(14)).foregroundStyle(has ? CF.ink : CF.soft)
                .lineLimit(1).truncationMode(.tail)
                .padding(.horizontal, 3).padding(.bottom, 2)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(Color(hex: has ? "#E3CDA6" : "#C9A77C")).frame(height: 1.5)
                }
                .frame(maxWidth: 300)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(has ? "Note to go with it: \(note)" : "Add a note to go with it")
    }
}

/// The sheet's outline: its sides and rounded top, no bottom.
private struct SheetEdge: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let rad: CGFloat = 26, i: CGFloat = 1.25
        p.move(to: CGPoint(x: r.minX + i, y: r.maxY + 4))
        p.addLine(to: CGPoint(x: r.minX + i, y: r.minY + rad))
        p.addArc(center: CGPoint(x: r.minX + rad, y: r.minY + rad), radius: rad - i, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        p.addLine(to: CGPoint(x: r.maxX - rad, y: r.minY + i))
        p.addArc(center: CGPoint(x: r.maxX - rad, y: r.minY + rad), radius: rad - i, startAngle: .degrees(270), endAngle: .degrees(360), clockwise: false)
        p.addLine(to: CGPoint(x: r.maxX - i, y: r.maxY + 4))
        return p
    }
}
