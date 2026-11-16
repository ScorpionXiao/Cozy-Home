import SwiftUI

/// The Shop: a short drawer along the bottom (Shannon, 15 Nov), so the room stays in view. "Shop", your coins and ✕ on
/// top; the aisles as a row of chips (the furniture aisles first, Beds first, then Spaces); and one row of the aisle's
/// pieces scrolling sideways.
///
/// Tap furniture and the drawer closes and puts it in your room to try (HouseView.tryOn): move it, then the green check
/// buys it, or ✕ takes it away and opens the drawer again where you were. Spaces (kinds of room, bought once) still
/// use the buy bar.
struct StoreView: View {
    @EnvironmentObject var store: HouseStore
    var onClose: () -> Void
    var onTryOn: (ItemDefinition) -> Void = { _ in }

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

    /// Furniture first, starting with Beds; the kinds of space (Peach Pod, Cottage...) come last (Shannon, 15 Nov).
    private static let aisles: [Aisle] =
        ItemCatalog.aisles.map { Aisle(name: $0.name, icon: $0.icon, wares: $0.items.map { .piece($0) }) }
        + [Aisle(name: "Spaces", icon: "c2s_kind_mushroom", wares: Treehouse.kinds.map { .kind($0) })]

    /// Which aisle and which piece the drawer was showing: kept by HouseView, so the drawer opens again exactly where
    /// the player left it (after trying a piece and tapping ✕).
    @Binding var aisle: String?
    @Binding var scrolledTo: String?
    @State private var pick: Ware?

    private let brown = Color(hex: "#4A2F1C")
    private let wood = Color(hex: "#5A3D29")
    private let paper = Color(hex: "#FBF4E9")
    private let accent = Color(hex: "#E9763D")

    private var current: Aisle { Self.aisles.first { $0.id == aisle } ?? Self.aisles[0] }

    /// A short drawer along the bottom (Shannon, 15 Nov: option A), so the room stays in view while shopping: the
    /// aisles as chips in a row, and one row of the aisle's pieces scrolling sideways (the next card peeks in).
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Capsule().fill(Color(hex: "#DDCDB4")).frame(width: 40, height: 5).frame(maxWidth: .infinity)
            HStack(spacing: 8) {
                Text("Shop").font(.system(size: 21, weight: .heavy, design: .rounded)).foregroundStyle(brown)
                Spacer()
                CoinPill(coins: store.wallet.coins, scale: 0.8)
                Button(action: onClose) {
                    Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).foregroundStyle(brown)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close the Shop")
            }
            .padding(.horizontal, 16)
            aisleChips
            shelf
                .overlay(alignment: .bottom) {
                    if let pick {
                        buyBar(pick)
                            .padding(.horizontal, 12)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .animation(.easeOut(duration: 0.2), value: pick)
        }
        .padding(.top, 8).padding(.bottom, 12)
        .background(
            UnevenRoundedRectangle(topLeadingRadius: 24, topTrailingRadius: 24)
                .fill(paper)
                .overlay(UnevenRoundedRectangle(topLeadingRadius: 24, topTrailingRadius: 24).strokeBorder(wood, lineWidth: 2.5))
                .padding(.bottom, -40)
                .ignoresSafeArea(edges: .bottom))
        .onChange(of: aisle) { _, _ in pick = nil }
    }

    // MARK: Aisles (a row of chips)

    private var aisleChips: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(Self.aisles) { a in
                        let on = a.id == current.id
                        Button {
                            withAnimation(.easeOut(duration: 0.2)) { aisle = a.id; scrolledTo = nil }
                        } label: {
                            HStack(spacing: 5) {
                                picture(a.icon).frame(width: 24, height: 22)
                                Text(a.name).font(.system(size: 13, weight: .heavy, design: .rounded))
                            }
                            .foregroundStyle(on ? Color(hex: "#D9653B") : brown)
                            .padding(.leading, 7).padding(.trailing, 12).frame(height: 34)
                            .background(Capsule().fill(on ? Color(hex: "#F7DFCB") : Color(hex: "#FFFDF7")))
                            .overlay(Capsule().strokeBorder(on ? Color(hex: "#D9653B") : Color(hex: "#D9C4A3"), lineWidth: 2))
                        }
                        .buttonStyle(.plain)
                        .id(a.id)
                    }
                }
                .padding(.horizontal, 12)
            }
            .onAppear { reader.scrollTo(current.id, anchor: .center) }
        }
    }

    // MARK: The aisle's pieces (one row, sideways)

    private var shelf: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(current.wares) { ware in card(ware).frame(width: 98).id(ware.id) }
                }
                .scrollTargetLayout()
                .padding(.horizontal, 12)
            }
            .scrollPosition(id: $scrolledTo, anchor: .leading)
            .onAppear {
                // Back where the player left it (the binding alone doesn't scroll a row that's only just appeared).
                guard let id = scrolledTo else { return }
                DispatchQueue.main.async { reader.scrollTo(id, anchor: .leading) }
            }
        }
        .frame(height: 132)
        .id(current.id)                     // a fresh row (from its start) for each aisle
    }

    private func card(_ ware: Ware) -> some View {
        Button {
            switch ware {
            case .piece(let def): onTryOn(def)
            case .kind: pick = pick == ware ? nil : ware
            }
        } label: {
            VStack(spacing: 3) {
                RoundedRectangle(cornerRadius: 14)
                    .fill(pick == ware ? Color(hex: "#FBE3D3") : Color(hex: "#F5E4CF"))
                    .frame(height: 84)
                    .overlay(picture(ware.picture).padding(8))
                    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(pick == ware ? Color(hex: "#D9653B") : .clear, lineWidth: 2))
                    .overlay(alignment: .topTrailing) {
                        if let badge = badge(ware) {
                            Text(badge)
                                .font(.system(size: 10, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 5).padding(.vertical, 1)
                                .background(Capsule().fill(wood))
                                .padding(5)
                        }
                    }
                Text(ware.name)
                    .font(.system(size: 11.5, weight: .heavy, design: .rounded))
                    .lineLimit(1).minimumScaleFactor(0.75)
                HStack(spacing: 4) {
                    CoinDot(size: 12)
                    Text("\(ware.price)").font(.system(size: 12.5, weight: .heavy, design: .rounded))
                }
            }
            .foregroundStyle(brown)
        }
        .buttonStyle(.plain)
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

    // MARK: Buy bar

    private func buyBar(_ ware: Ware) -> some View {
        let owned: Bool = { if case .kind(let k) = ware { return store.owns(k) } else { return false } }()
        let short = ware.price - store.wallet.coins
        let can = !owned && short <= 0 && store.walletLoaded
        return HStack(spacing: 10) {
            picture(ware.picture).frame(width: 44, height: 40)
            VStack(alignment: .leading, spacing: 1) {
                Text(ware.name).font(.system(size: 14, weight: .heavy, design: .rounded)).foregroundStyle(brown).lineLimit(1)
                Text(note(ware, owned: owned))
                    .font(.system(size: 11, weight: .bold, design: .rounded)).foregroundStyle(Color(hex: "#8A6240")).lineLimit(2)
            }
            Spacer(minLength: 0)
            Button { buy(ware) } label: {
                HStack(spacing: 6) {
                    if can { CoinDot(size: 13) }
                    Text(owned ? "Yours" : (short > 0 ? "Need \(short) more" : "\(ware.price) · Buy"))
                        .font(.system(size: 13.5, weight: .heavy, design: .rounded))
                }
                .foregroundStyle(can ? .white : Color(hex: "#7A6A58"))
                .padding(.horizontal, 13).frame(height: 38)
                .background(RoundedRectangle(cornerRadius: 14).fill(can ? accent : Color(hex: "#EADCC6")))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(wood, lineWidth: 2))
            }
            .buttonStyle(.plain)
            .disabled(!can)
        }
        .padding(.leading, 10).padding(.trailing, 7).padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 18).fill(.white).shadow(color: wood, radius: 0, y: 4))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(wood, lineWidth: 2))
    }

    private func note(_ ware: Ware, owned: Bool) -> String {
        switch ware {
        case .kind:
            return owned ? "Yours: switch to it in Decorate → Space" : "A whole room: its inside wall and its outside"
        case .piece(let d):
            let n = store.ownCount(d)
            return n > 0 ? "You have \(n)" : "Goes to your storage"
        }
    }

    private func buy(_ ware: Ware) {
        switch ware {
        case .kind(let k): store.buy(k)
        case .piece(let d): store.buy(d)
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
                .shadow(color: Color(hex: "#5A3D29").opacity(0.3), radius: 0, y: 2 * scale)
            Text(coins.formatted())
                .font(.system(size: 14.5 * scale, weight: .heavy, design: .rounded))
                .foregroundStyle(Color(hex: "#4A2F1C"))
                .monospacedDigit()
        }
        .padding(.trailing, 12 * scale)
        .background {
            Capsule().fill(Color(hex: "#FFF8EC"))
                .overlay(Capsule().strokeBorder(Color(hex: "#5A3D29"), lineWidth: 2.5))
                .shadow(color: Color(hex: "#5A3D29").opacity(0.25), radius: 0, y: 2)
                .frame(height: 30 * scale)
                .padding(.leading, 19 * scale)          // the pill starts under the coin's middle
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(coins) coins")
    }
}
