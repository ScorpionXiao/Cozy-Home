import SwiftUI

/// The Shop: a short drawer along the bottom (Shannon, 15 Nov), so the room stays in view. "Shop", your coins and ✕ on
/// top; the aisles as a row of chips (Spaces first, then the furniture aisles); and one row of the aisle's pieces
/// scrolling sideways. Both rows scroll inside the drawer's border, never under it.
///
/// Tap furniture and the drawer closes and puts it in your room to try (HouseView.tryOn): move it, then the green check
/// buys it, or ✕ takes it away and opens the drawer again where you were. Spaces (kinds of room, bought once) work the
/// same way on the tree (HouseView.trySpace): your deck shows the space, with ✕ and ✓ above it.
struct StoreView: View {
    @EnvironmentObject var store: HouseStore
    var onClose: () -> Void
    var onTryOn: (ItemDefinition) -> Void = { _ in }
    var onTrySpace: (Treehouse.Kind) -> Void = { _ in }
    /// Opened on the big deck's terraces: only the group sets drawn for them (Shannon, 16 Nov). Everywhere else the
    /// group sets aren't sold.
    var terraces = false

    /// One thing on a shelf: a kind of space or a piece of furniture.
    private enum Ware: Identifiable, Equatable {
        case kind(Treehouse.Kind)
        case piece(ItemDefinition)

        var id: String {
            switch self {
            case .kind(let k): return k.bagKey
            case .piece(let d): return d.id
            }
        }
        var name: String {
            switch self {
            case .kind(let k): return k.name
            case .piece(let d): return d.name
            }
        }
        var price: Int {
            switch self {
            case .kind(let k): return k.price
            case .piece(let d): return d.price
            }
        }
        var picture: String {
            switch self {
            case .kind(let k): return k.outside
            case .piece(let d): return d.assetName
            }
        }
    }

    private struct Aisle: Identifiable {
        let name: String
        let icon: String
        let wares: [Ware]
        var id: String { name }
    }

    /// The kinds of space (Peach Pod, Cottage...) are the first chip, then the furniture aisles (Shannon, 15 Nov evening;
    /// that morning Spaces was last).
    private static let allAisles: [Aisle] =
        [Aisle(name: "Spaces", icon: "c2s_kind_mushroom", wares: Treehouse.kinds.map { .kind($0) })]
        + ItemCatalog.aisles.map { Aisle(name: $0.name, icon: $0.icon, wares: $0.items.map { .piece($0) }) }

    /// The Shop opens on the first furniture aisle (Beds), not on Spaces: the guide says "tap a piece and it pops into
    /// your room to try", and spaces are bought with the buy bar instead.
    private var aisles: [Aisle] {
        Self.allAisles.filter { Treehouse.terracesAisles.contains($0.name) == terraces }
    }
    private var opening: Aisle { aisles.first { $0.name != "Spaces" } ?? aisles[0] }

    /// Which aisle and which piece the drawer was showing: kept by HouseView, so the drawer opens again exactly where
    /// the player left it (after trying a piece and tapping ✕).
    @Binding var aisle: String?
    @Binding var scrolledTo: String?

    // Rumik's onboarding colours (see TreeStyle.swift): a light honey sheet with cream cards.
    private let brown = TH.brown
    private let wood = TH.honey
    private let paper = TH.panel
    private let accent = TH.brown

    private var current: Aisle { aisles.first { $0.id == aisle } ?? opening }

    /// A short drawer along the bottom (Shannon, 15 Nov: option A), so the room stays in view while shopping: the
    /// aisles as chips in a row, and one row of the aisle's pieces scrolling sideways (the next card peeks in).
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Capsule().fill(TH.honey).frame(width: 40, height: 5).frame(maxWidth: .infinity)
            HStack(spacing: 8) {
                Text("Shop").font(OB.title(21)).foregroundStyle(brown)
                Spacer()
                CoinPill(coins: store.wallet.coins, scale: 0.8)
                Button {
                    Sound.play("ui_sheet_down")
                    onClose()
                } label: {
                    Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).foregroundStyle(brown)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close the Shop")
            }
            .padding(.horizontal, 16)
            aisleChips
            shelf
        }
        .padding(.top, 8).padding(.bottom, 12)
        .onDisappear { store.markShopSeen() }          // "New" is only new once
        .background(
            UnevenRoundedRectangle(topLeadingRadius: 24, topTrailingRadius: 24)
                .fill(paper)
                .overlay(UnevenRoundedRectangle(topLeadingRadius: 24, topTrailingRadius: 24).strokeBorder(TH.honey, lineWidth: 2))
                .padding(.bottom, -40)
                .ignoresSafeArea(edges: .bottom))
    }

    // MARK: Aisles (a row of chips)

    private var aisleChips: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(aisles) { a in
                        let on = a.id == current.id
                        Button {
                            Haptics.selection()
                            Sound.play("ui_tab")
                            withAnimation(.easeOut(duration: 0.2)) { aisle = a.id; scrolledTo = nil }
                        } label: {
                            HStack(spacing: 5) {
                                picture(a.icon).frame(width: 24, height: 22)
                                Text(a.name).font(OB.title(13))
                            }
                            .foregroundStyle(on ? TH.butter : brown)
                            .padding(.leading, 7).padding(.trailing, 12).frame(height: 34)
                            .background(Capsule().fill(on ? TH.brown : TH.card))
                            .overlay(Capsule().strokeBorder(on ? .clear : TH.honey, lineWidth: 1.5))
                        }
                        .buttonStyle(.plain)
                        .id(a.id)
                    }
                }
                .padding(.horizontal, Self.rowInset)
            }
            .insideBorder()
            .onAppear { reader.scrollTo(current.id, anchor: .center) }
        }
    }

    /// Where the two sideways rows start: lined up with "Shop" (16 pt in) once `insideBorder` has taken its 12.
    private static let rowInset: CGFloat = 4

    // MARK: The aisle's pieces (one row, sideways)

    private var shelf: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(shelved(current.wares)) { ware in card(ware).frame(width: 98).id(ware.id) }
                }
                .scrollTargetLayout()
                .padding(.horizontal, Self.rowInset)
            }
            .scrollPosition(id: $scrolledTo, anchor: .leading)
            .insideBorder()
            .onAppear {
                // Back where the player left it (the binding alone doesn't scroll a row that's only just appeared).
                guard let id = scrolledTo else { return }
                DispatchQueue.main.async { reader.scrollTo(id, anchor: .leading) }
            }
        }
        .frame(height: 132)
        .id(current.id)                     // a fresh row (from its start) for each aisle
    }

    /// Unlocked pieces first (in the aisle's order), then the locked ones by the level they open at.
    private func shelved(_ wares: [Ware]) -> [Ware] {
        let open = wares.filter { lockLevel($0) == nil }
        let locked = wares.filter { lockLevel($0) != nil }
            .enumerated()
            .sorted { (lockLevel($0.element) ?? 0, $0.offset) < (lockLevel($1.element) ?? 0, $1.offset) }
            .map(\.element)
        return open + locked
    }

    /// The level a piece needs, if you haven't reached it (spaces are never locked).
    private func lockLevel(_ ware: Ware) -> Int? {
        guard case .piece(let def) = ware, !store.isUnlocked(def) else { return nil }
        return Progression.unlockLevel(of: def)
    }

    /// Not enough coins for it (Rumik, 18 Nov: say so on the card, before it's tried in the room). A space you
    /// already own costs nothing more.
    private func tooDear(_ ware: Ware) -> Bool {
        if case .kind(let k) = ware, store.owns(k) { return false }
        return store.walletLoaded && ware.price > store.wallet.coins
    }

    private func card(_ ware: Ware) -> some View {
        let locked = lockLevel(ware)
        let short = locked == nil && tooDear(ware)
        return Button {
            if case .piece(let def) = ware, locked != nil {
                Haptics.light()
                Sound.play("ui_error")
                store.status = store.lockedMessage(def)
                return
            }
            if short {
                Haptics.warning()
                Sound.play("ui_warn")
                store.status = "You need \(ware.price - store.wallet.coins) more coins for the \(ware.name.lowercased()). Chores pay coins!"
                return
            }
            Haptics.selection()
            Sound.play("ui_pop")
            switch ware {
            case .piece(let def): onTryOn(def)
            case .kind(let k): onTrySpace(k)
            }
        } label: {
            VStack(spacing: 3) {
                RoundedRectangle(cornerRadius: 14)
                    .fill(TH.panel)
                    .frame(height: 84)
                    .overlay(picture(ware.picture).padding(8).opacity(locked != nil ? 0.38 : (short ? 0.6 : 1)))
                    .overlay {
                        if locked != nil {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(TH.brown.opacity(0.75))
                        }
                    }
                    .overlay(alignment: .topLeading) {
                        if case .piece(let def) = ware, store.isNew(def) {
                            Text("New")
                                .font(OB.title(11))
                                .foregroundStyle(TH.card)
                                .padding(.horizontal, 6).padding(.vertical, 1)
                                .background(Capsule().fill(TH.alert))       // just unlocked: "look at this"
                                .padding(5)
                        }
                    }
                    .overlay(alignment: .topTrailing) {
                        if let badge = badge(ware) {
                            Text(badge)
                                .font(OB.title(11))
                                .foregroundStyle(TH.butter)
                                .padding(.horizontal, 6).padding(.vertical, 1)
                                .background(Capsule().fill(brown))
                                .padding(5)
                        }
                    }
                Text(ware.name)
                    .font(OB.title(11.5))
                    .lineLimit(1).minimumScaleFactor(0.75)
                if let locked {
                    HStack(spacing: 3) {
                        Image(systemName: "lock.fill").font(.system(size: 10, weight: .bold))
                        Text("Lv \(locked)").font(OB.title(12.5))
                    }
                    .foregroundStyle(TH.soft)
                } else {
                    HStack(spacing: 4) {
                        CoinDot(size: 12).opacity(short ? 0.55 : 1)
                        Text("\(ware.price)").font(OB.title(12.5))
                            .foregroundStyle(short ? TH.danger : brown)          // not enough coins: red price
                    }
                }
            }
            .foregroundStyle(brown)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(locked.map { "\(ware.name), unlocks at level \($0)" }
                            ?? "\(ware.name), \(ware.price) coins\(short ? ", not enough coins" : "")")
    }

    /// "×2" on furniture you own, "✓" on a kind of space that's yours.
    private func badge(_ ware: Ware) -> String? {
        switch ware {
        case .kind(let k): return store.owns(k) ? "✓" : nil
        case .piece(let d):
            let n = store.ownCount(d)
            return n > 0 ? "×\(n)" : nil
        }
    }

    @ViewBuilder
    private func picture(_ name: String) -> some View {
        if let image = NodeFactory.image(named: name) {
            Image(uiImage: image).resizable().scaledToFit()
        } else {
            Color.clear
        }
    }
}

/// A small gold coin, for prices on cards and buttons.
/// A sideways row inside the Shop drawer: it scrolls within 12 pt of the drawer's edges and fades out just before them,
/// so chips and cards never run under the drawer's border (Shannon, 15 Nov evening).
private struct InsideBorder: ViewModifier {
    func body(content: Content) -> some View {
        content
            .clipped()
            .mask(HStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing).frame(width: 10)
                Rectangle()
                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 10)
            })
            .padding(.horizontal, 12)
    }
}

private extension View {
    func insideBorder() -> some View { modifier(InsideBorder()) }
}

struct CoinDot: View {
    var size: CGFloat = 14
    var body: some View { GoldCoin().frame(width: size, height: size) }
}

/// The gold coin with a sparkle from Shannon's treehouse design (12 Nov, `make_demo_v3.py`): a gold ring with a brown
/// outline, a lighter disc, a four-point sparkle and a little highlight. Drawn on a 40 × 40 grid, scaled to fit.
struct GoldCoin: View {
    var body: some View {
        Canvas { ctx, size in
            let k = min(size.width, size.height) / 40
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * k, y: y * k) }
            func circle(_ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: (20 - r) * k, y: (20 - r) * k, width: 2 * r * k, height: 2 * r * k)) }
            ctx.fill(circle(18.2), with: .color(Color(hex: "#F2C24E")))
            ctx.stroke(circle(18.2), with: .color(Color(hex: "#5A3D29")), lineWidth: 2.6 * k)
            ctx.fill(circle(12.6), with: .color(Color(hex: "#F7D06A")))
            ctx.stroke(circle(12.6), with: .color(Color(hex: "#C99230")), lineWidth: 1.6 * k)
            var star = Path()
            star.move(to: p(20, 11.5))
            star.addCurve(to: p(28.5, 20), control1: p(21, 17), control2: p(23, 19))
            star.addCurve(to: p(20, 28.5), control1: p(23, 21), control2: p(21, 23))
            star.addCurve(to: p(11.5, 20), control1: p(19, 23), control2: p(17, 21))
            star.addCurve(to: p(20, 11.5), control1: p(17, 19), control2: p(19, 17))
            star.closeSubpath()
            ctx.fill(star, with: .color(Color(hex: "#FFF6D2")))
            ctx.stroke(star, with: .color(Color(hex: "#C99230")), style: StrokeStyle(lineWidth: 1.2 * k, lineJoin: .round))
            var shine = Path()
            shine.addArc(center: p(20, 20), radius: 11 * k, startAngle: .degrees(-155), endAngle: .degrees(-118), clockwise: false)
            ctx.stroke(shine, with: .color(Color(hex: "#FFF2B8")), style: StrokeStyle(lineWidth: 2 * k, lineCap: .round))
        }
    }
}

/// Your coins: the big gold coin overlapping the left end of a cream pill (Shannon's design from 12 Nov, brought
/// back 15 Nov). At the top right of the tree and the rooms, in the Shop and in the Activities.
struct CoinPill: View {
    let coins: Int
    /// 1 in sheets; bigger on the game screen's top right.
    var scale: CGFloat = 1
    var body: some View {
        HStack(spacing: 5 * scale) {
            GoldCoin()
                .frame(width: 38 * scale, height: 38 * scale)
                .shadow(color: TH.shadow, radius: 6, y: 3)
            // Counts to a new total instead of jumping: up as chore coins land, down when you buy something.
            CountingNumber(value: Double(coins))
                .font(OB.title(14.5 * scale))
                .foregroundStyle(TH.brown)
                .monospacedDigit()
                .animation(.easeOut(duration: 0.4), value: coins)
        }
        .padding(.trailing, 12 * scale)
        .background {
            Capsule().fill(TH.card)
                .overlay(Capsule().strokeBorder(TH.honey, lineWidth: 2))
                .shadow(color: TH.shadow, radius: 6, y: 3)
                .frame(height: 30 * scale)
                .padding(.leading, 19 * scale)          // the pill starts under the coin's middle
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(coins) coins")
    }
}
