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

    private let brown = Color(hex: "#4A2F1C")
    private let wood = Color(hex: "#5A3D29")
    private let paper = Color(hex: "#FBF4E9")
    private let accent = Color(hex: "#E9763D")

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // The "Store" tab sticking up from the sheet's top-left corner.
            Text("Store")
                .font(.system(size: 24, weight: .heavy, design: .rounded))
                .foregroundStyle(brown)
                .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 6)
                .background(UnevenRoundedRectangle(topLeadingRadius: 22, topTrailingRadius: 22).fill(paper))
                .overlay(UnevenRoundedRectangle(topLeadingRadius: 22, topTrailingRadius: 22).strokeBorder(wood, lineWidth: 2))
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
                        Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).foregroundStyle(brown)
                            .frame(width: 30, height: 30)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close")
                }
                .padding(.horizontal, 10).padding(.top, 8).padding(.bottom, 6)

                HStack(spacing: 0) {
                    aisleList
                    Rectangle().fill(Color(hex: "#E7D7BF")).frame(width: 2)
                    shelves
                }
            }
            .background(UnevenRoundedRectangle(topTrailingRadius: 22).fill(paper))
            .overlay(UnevenRoundedRectangle(topTrailingRadius: 22).strokeBorder(wood, lineWidth: 2))
            .overlay(alignment: .bottom) {
                if let pick {
                    buyBar(pick)
                        .padding(10)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.easeOut(duration: 0.2), value: pick)
        }
    }

    // MARK: Aisles (left)

    private var aisleList: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 3) {
                ForEach(Self.aisles) { a in
                    Button { Haptics.selection(); Sound.play("ui_tab"); withAnimation { aisle = a.id } } label: {
                        VStack(spacing: 2) {
                            picture(a.icon).frame(width: 56, height: 40)
                            Text(a.name).font(.system(size: 13, weight: .heavy, design: .rounded))
                        }
                        .foregroundStyle(aisle == a.id ? Color(hex: "#D9653B") : brown)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(RoundedRectangle(cornerRadius: 10).fill(aisle == a.id ? Color(hex: "#F7DFCB") : .clear))
                        .overlay(alignment: .leading) {
                            if aisle == a.id {
                                Capsule().fill(Color(hex: "#D9653B")).frame(width: 4).padding(.vertical, 6).offset(x: -7)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.leading, 10).padding(.trailing, 6).padding(.bottom, 20)
        }
        .frame(width: 94)
    }

    // MARK: Shelves (right)

    private var shelves: some View {
        ScrollView(showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: 10) {
                ForEach(Self.aisles) { a in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(a.name)
                            .font(.system(size: 22, weight: .heavy, design: .rounded))
                            .foregroundStyle(brown)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 3), spacing: 12) {
                            ForEach(a.wares) { ware in card(ware) }
                        }
                        Rectangle().fill(Color(hex: "#EADCC6")).frame(height: 2).padding(.top, 6)
                    }
                    .id(a.id)
                }
            }
            .scrollTargetLayout()
            .padding(.leading, 12).padding(.trailing, 10)
            .padding(.bottom, pick == nil ? 24 : 96)
        }
        // The aisle list follows the shelf as it scrolls, and tapping an aisle jumps to it.
        .scrollPosition(id: $aisle, anchor: .top)
    }

    private func card(_ ware: Ware) -> some View {
        Button { Haptics.selection(); Sound.play("ui_pop"); pick = pick == ware ? nil : ware } label: {
            VStack(spacing: 3) {
                RoundedRectangle(cornerRadius: 14)
                    .fill(pick == ware ? Color(hex: "#FBE3D3") : Color(hex: "#F5E4CF"))
                    .aspectRatio(1, contentMode: .fit)
                    .overlay(picture(ware.picture).padding(9))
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
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                HStack(spacing: 4) {
                    CoinDot(size: 13)
                    Text("\(ware.price)").font(.system(size: 13, weight: .heavy, design: .rounded))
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
                .font(.system(size: 14, weight: .heavy, design: .rounded))
                .foregroundStyle(Color(hex: "#4A2F1C"))
        }
        .padding(.leading, 7).padding(.trailing, 10).frame(height: 30)
        .background(Capsule().fill(Color(hex: "#FFF3DF")))
        .overlay(Capsule().strokeBorder(Color(hex: "#5A3D29"), lineWidth: 2))
    }
}
