import SwiftUI

/// The Store sheet, laid out like the v3 demo: a "Store" tab on top, your coins and a close
/// button, the aisles down the left, and the shelves on the right (three cards across, one
/// section per aisle). Tap a card and the buy bar slides up.
///
/// Spaces come first (kinds of room, bought once), then the furniture aisles from the catalog.
/// Furniture you buy goes to your storage and shows up in Decorate.
struct StoreView: View {
    @EnvironmentObject var store: HouseStore
    var onClose: () -> Void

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

    private static let aisles: [Aisle] =
        [Aisle(name: "Spaces", icon: "c2s_kind_mushroom", wares: Treehouse.kinds.map { .kind($0) })]
        + ItemCatalog.aisles.map { Aisle(name: $0.name, icon: $0.icon, wares: $0.items.map { .piece($0) }) }

    @State private var aisle: String? = StoreView.aisles.first?.id
    @State private var pick: Ware?

    // Rumik's onboarding colours (see TreeStyle.swift): a light honey sheet with cream cards.
    private let brown = TH.brown
    private let wood = TH.honey
    private let paper = TH.panel
    private let accent = TH.brown

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // The "Store" tab sticking up from the sheet's top-left corner.
            Text("Store")
                .font(OB.title(26))
                .foregroundStyle(brown)
                .padding(.horizontal, 24).padding(.top, 14).padding(.bottom, 6)
                .background(UnevenRoundedRectangle(topLeadingRadius: 24, topTrailingRadius: 24).fill(paper))
                .offset(y: 2)
                .zIndex(1)

            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Spacer()
                    CoinPill(coins: store.wallet.coins)
                    Button {
                        Sound.play("ui_sheet_down")
                        onClose()
                    } label: {
                        Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).foregroundStyle(brown)
                            .frame(width: 32, height: 32)
                            .background(Circle().fill(TH.card))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close")
                }
                .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 10)

                HStack(spacing: 0) {
                    aisleList
                    Rectangle().fill(wood).frame(width: 2)
                    shelves
                }
            }
            .background(UnevenRoundedRectangle(topTrailingRadius: 26).fill(paper).shadow(color: TH.shadow, radius: 12, y: -4))
            .overlay(alignment: .bottom) {
                if let pick {
                    buyBar(pick)
                        .padding(14)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.easeOut(duration: 0.2), value: pick)
        }
    }

    // MARK: Aisles (left)

    private var aisleList: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 6) {
                ForEach(Self.aisles) { a in
                    Button { Haptics.selection(); Sound.play("ui_tab"); withAnimation { aisle = a.id } } label: {
                        VStack(spacing: 4) {
                            picture(a.icon).frame(width: 56, height: 40)
                            Text(a.name).font(OB.text(13))
                        }
                        .foregroundStyle(aisle == a.id ? brown : TH.soft)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 14).fill(aisle == a.id ? TH.card : .clear))
                        .overlay(alignment: .leading) {
                            if aisle == a.id {
                                Capsule().fill(brown).frame(width: 4).padding(.vertical, 8).offset(x: -7)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.leading, 14).padding(.trailing, 8).padding(.bottom, 24)
        }
        .frame(width: 102)
    }

    // MARK: Shelves (right)

    private var shelves: some View {
        ScrollView(showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: 18) {
                ForEach(Self.aisles) { a in
                    VStack(alignment: .leading, spacing: 14) {
                        Text(a.name)
                            .font(OB.title(22))
                            .foregroundStyle(brown)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 18) {
                            ForEach(a.wares) { ware in card(ware) }
                        }
                        THLine().stroke(wood, style: StrokeStyle(lineWidth: 2, dash: [6, 5])).frame(height: 2).padding(.top, 6)
                    }
                    .id(a.id)
                }
            }
            .scrollTargetLayout()
            .padding(.leading, 16).padding(.trailing, 16).padding(.top, 4)
            .padding(.bottom, pick == nil ? 28 : 108)
        }
        // The aisle list follows the shelf as it scrolls, and tapping an aisle jumps to it.
        .scrollPosition(id: $aisle, anchor: .top)
    }

    private func card(_ ware: Ware) -> some View {
        Button { Haptics.selection(); Sound.play("ui_pop"); pick = pick == ware ? nil : ware } label: {
            VStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 18)
                    .fill(pick == ware ? TH.butter : TH.card)
                    .aspectRatio(1, contentMode: .fit)
                    .overlay(picture(ware.picture).padding(12))
                    .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(pick == ware ? wood : .clear, lineWidth: 3))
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
                    .font(OB.title(12.5, heavy: false))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                HStack(spacing: 4) {
                    CoinDot(size: 13)
                    Text("\(ware.price)").font(OB.title(13))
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
        return HStack(spacing: 12) {
            picture(ware.picture).frame(width: 44, height: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(ware.name).font(OB.title(15)).foregroundStyle(brown).lineLimit(1)
                Text(note(ware, owned: owned))
                    .font(OB.text(11.5)).foregroundStyle(TH.soft).lineLimit(2)
            }
            Spacer(minLength: 0)
            Button { buy(ware) } label: {
                HStack(spacing: 6) {
                    if can { CoinDot(size: 13) }
                    Text(owned ? "Yours" : (short > 0 ? "Need \(short) more" : "\(ware.price) · Buy"))
                        .font(OB.title(14)).padding(.top, 2)
                }
                .foregroundStyle(can ? TH.butter : TH.card)
                .padding(.horizontal, 14).frame(height: 40)
                .background(RoundedRectangle(cornerRadius: 15).fill(can ? accent : TH.off))
            }
            .buttonStyle(.plain)
            .disabled(!can)
        }
        .padding(.leading, 14).padding(.trailing, 10).padding(.vertical, 10)
        .thCard(radius: 20)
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
        let bought: Bool
        switch ware {
        case .kind(let k): bought = store.buy(k)
        case .piece(let d): bought = store.buy(d)
        }
        if bought {
            Haptics.success()
            Sound.play("jg_buy")
        } else {
            Haptics.warning()
            Sound.play("ui_warn")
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

/// The gold coin from the design.
struct CoinDot: View {
    var size: CGFloat = 14
    var body: some View {
        Circle().fill(Color(hex: "#F2C24E"))
            .overlay(Circle().strokeBorder(Color(hex: "#9A6A2A"), lineWidth: 1.5))
            .frame(width: size, height: size)
    }
}

/// Your coins, as shown at the top right of the tree, the rooms and the Store.
struct CoinPill: View {
    let coins: Int
    var body: some View {
        HStack(spacing: 5) {
            CoinDot(size: 16)
            Text(coins.formatted())
                .font(OB.title(15))
                .foregroundStyle(TH.brown)
                .padding(.top, 2)
        }
        .padding(.leading, 8).padding(.trailing, 13).frame(height: 34)
        .background(Capsule().fill(TH.card))
        .overlay(Capsule().strokeBorder(TH.honey, lineWidth: 2))
    }
}

/// A straight line across (for the dashed shelf dividers).
struct THLine: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return p
    }
}
