import SwiftUI

/// A drink given to a friend.
struct CafeGift: Identifiable {
    let id = UUID()
    let drink: CafeDrink
    let to: String          // their player id
    let note: String
    let at: Date
}

/// The café's screens (the sim's `S.screen`).
enum CafeScreen: Equatable { case deck, drinks, flowers }

/// What's going on in the café: where you are and stand, the toast, the zoom between the deck and a hut.
@MainActor
final class CafeModel: ObservableObject {
    @Published var screen: CafeScreen = .deck
    /// Your feet on the deck (the sim's `S.pos`).
    @Published var pos = CGPoint(x: 190, y: 648)
    @Published var walking = false
    @Published var toast: String?
    @Published var react: (id: Int, text: String)?
    /// The hut the zoom pivots on (the sim's `HUTPT`), and whether a zoom is running (no taps then).
    @Published var pivot = CafeModel.hutPoint[.drinks]!
    @Published var busy = false
    /// The drinks you made and kept (in memory for now; sipping them comes later).
    @Published var bag: [CafeDrink] = []
    /// Drinks given to friends (in memory: carrying them to their gift nook is built separately).
    @Published var sentGifts: [CafeGift] = []
    /// When the basket last caught a drink (it bounces).
    @Published var basketBounce: Date?
    /// Secret recipes made at least once ("New recipe found!" the first time).
    var foundSecrets: Set<String> = []
    /// The drinks hut's counter (reset each time you walk in).
    let hut = CafeHutModel()
    weak var store: HouseStore?

    /// Where you stand to use each spot, and the zoom pivot of each hut (sim: `SPOT`, `HUTPT`).
    static let spot: [String: CGPoint] = ["drinks": CGPoint(x: 316, y: 338), "flowers": CGPoint(x: 196, y: 585),
                                          "picnic": CGPoint(x: 300, y: 590), "hammock": CGPoint(x: 132, y: 352)]
    static let hutPoint: [CafeScreen: CGPoint] = [.drinks: CGPoint(x: 290, y: 236), .flowers: CGPoint(x: 83, y: 534)]

    private var walkToken = 0
    private var toastToken = 0
    private var reactToken = 0
    private var blockToken = 0

    init() {
        hut.cafe = self
    }

    /// No taps for a while (a step changing, coins being paid).
    func block(_ seconds: Double) {
        blockToken += 1
        let token = blockToken
        busy = true
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            if self?.blockToken == token { self?.busy = false }
        }
    }

    /// Give a drink you made to a friend. For now it's only remembered here (walking it over to their deck and their
    /// gift nook is being built separately); it leaves your bag.
    func give(drink: CafeDrink, to friend: String, note: String) {
        var d = drink
        d.note = note
        bag.removeAll { $0.id == drink.id }
        sentGifts.append(CafeGift(drink: d, to: friend, note: note, at: Date()))
        let name = CafeFriend.all(store).first { $0.id == friend }?.name ?? "your friend"
        say("Your \(drink.name.lowercased()) is on its way to \(name)\u{00A0}♡")
    }

    /// The sim's `charH`: 52 px tall at y ≤ 330, 96 at y ≥ 660.
    static func height(at y: CGFloat) -> CGFloat { (52 + 44 * min(max((y - 330) / 330, 0), 1)).rounded() }

    // MARK: Walking (the sim's floorTap / walkTo)

    func floorTap(_ p: CGPoint) {
        guard !busy, p.y >= 120, p.y <= 722 else { return }
        var x = min(max(p.x, 22), 353)
        let y = min(max(p.y, 334), 712)
        if x < 172, y > 404, y < 662 { x = 182 }          // the greenhouse
        walk(to: CGPoint(x: x, y: y))
    }

    /// Walk there, then `then` (a new walk cancels the old one's `then`).
    func walk(to target: CGPoint, then: (() -> Void)? = nil) {
        walkToken += 1
        let token = walkToken
        let distance = hypot(target.x - pos.x, target.y - pos.y)
        let ms = (min(950, max(260, distance * 3.2))).rounded()
        walking = true
        withAnimation(.easeInOut(duration: ms / 1000)) { pos = target }
        DispatchQueue.main.asyncAfter(deadline: .now() + ms / 1000) { [weak self] in
            guard let self, self.walkToken == token else { return }
            self.walking = false
            then?()
        }
    }

    // MARK: Messages

    func say(_ text: String) {
        toastToken += 1
        let token = toastToken
        toast = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.8) { [weak self] in
            if self?.toastToken == token { self?.toast = nil }
        }
    }

    func bubble(_ text: String) {
        reactToken += 1
        let token = reactToken
        react = (token, text)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            if self?.reactToken == token { self?.react = nil }
        }
    }

    // MARK: The zoom between the deck and a hut (the sim's hutZoom)

    func enter(_ hut: CafeScreen) {
        guard !busy, let point = Self.hutPoint[hut] else { return }
        pivot = point
        busy = true
        if hut == .drinks { self.hut.reset() }      // walking in always starts at the sampler, nothing picked
        Sound.play("sfx_door_open")
        DispatchQueue.main.async {
            withAnimation(CF.zoom(0.66)) { self.screen = hut }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { self.busy = false }
        }
    }

    func backToDeck() {
        guard !busy, screen != .deck, let point = Self.hutPoint[screen] else { return }
        let hut = screen
        pivot = point
        busy = true
        Sound.play("sfx_door_close")
        pos = Self.spot[hut == .drinks ? "drinks" : "flowers"] ?? pos      // you stand where you walked to
        DispatchQueue.main.async {
            withAnimation(CF.zoom(0.56)) { self.screen = .deck }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self.busy = false }
        }
    }
}

/// The café, full-screen: the deck, the drinks hut and the bouquet table.
struct CafeView: View {
    @EnvironmentObject var store: HouseStore
    @StateObject private var model = CafeModel()
    /// Your character from the app (Characters.swift), nil: the sim's own.
    var character: String?
    var onClose: () -> Void

    var body: some View {
        CafeBoard {
            ZStack(alignment: .topLeading) {
                screenView
                hud
                if model.screen == .drinks { CafeHutOverlay(hut: model.hut, model: model) }
                CafeToast(text: model.toast)
            }
            .allowsHitTesting(!model.busy)
        }
        .onAppear {
            model.store = store
            model.hut.store = store
        }
    }

    private var unit: UnitPoint { UnitPoint(x: model.pivot.x / CF.board.width, y: model.pivot.y / CF.board.height) }

    @ViewBuilder
    private var screenView: some View {
        ZStack(alignment: .topLeading) {
            switch model.screen {
            case .deck:
                CafeDeckScreen(model: model, character: character)
                    .transition(.asymmetric(insertion: .scale(scale: 2.3, anchor: unit).combined(with: .opacity),
                                            removal: .scale(scale: 2.8, anchor: unit).combined(with: .opacity)))
            case .drinks:
                CafeDrinksHut(hut: model.hut, character: character)
                    .transition(.asymmetric(insertion: .scale(scale: 0.45, anchor: unit).combined(with: .opacity),
                                            removal: .scale(scale: 0.42, anchor: unit).combined(with: .opacity)))
            case .flowers:
                CafeHutPlaceholder(background: "cf_bg_flowers", title: "Flowers")
                    .transition(.asymmetric(insertion: .scale(scale: 0.45, anchor: unit).combined(with: .opacity),
                                            removal: .scale(scale: 0.42, anchor: unit).combined(with: .opacity)))
            }
        }
        .frame(width: CF.board.width, height: CF.board.height, alignment: .topLeading)
    }

    /// The sign, back button and coins stay still while the screens zoom.
    @ViewBuilder
    private var hud: some View {
        switch model.screen {
        case .deck:
            CafeBackArrow { onClose() }
            CafeSign(title: "The café", subtitle: "Shared space")
        case .drinks:
            CafeBackPill { model.backToDeck() }
            CafeSign(title: "Drinks", subtitle: "The café")
        case .flowers:
            CafeBackPill { model.backToDeck() }
            CafeSign(title: "Flowers", subtitle: "The café")
        }
        if model.screen == .drinks {
            CafeHutCoins(hut: model.hut)
        } else {
            CafeCoins(coins: store.wallet.coins)
        }
    }
}

// MARK: - The deck

/// The café deck: the painted deck, the two huts with their swaying signs, the hammock, and you, walking.
struct CafeDeckScreen: View {
    @ObservedObject var model: CafeModel
    var character: String?

    var body: some View {
        ZStack(alignment: .topLeading) {
            CafeImage(name: CafeData.shared.background("deck"))
                .frame(width: 375, height: 812)
            // The floor: tap to walk.
            Color.clear
                .contentShape(Rectangle())
                .frame(width: 375, height: 812)
                .onTapGesture(coordinateSpace: .local) { p in model.floorTap(p) }
            hotspot(206, 146, 169, 180) { goIn("drinks", .drinks) }
            hotspot(0, 412, 166, 244) { goIn("flowers", .flowers) }
            hotspot(58, 226, 140, 106) {
                model.walk(to: CafeModel.spot["hammock"]!) {
                    model.bubble("zzz…")
                    model.say("A quiet spot to rest. Lying in the hammock would come with the sitting update.")
                }
            }
            sign("sign_drinks", x: 300, bottom: 158) { goIn("drinks", .drinks) }
            sign("sign_flowers", x: 92, bottom: 478) { goIn("flowers", .flowers) }
            me
        }
        .frame(width: 375, height: 812, alignment: .topLeading)
    }

    private func goIn(_ spot: String, _ hut: CafeScreen) {
        model.walk(to: CafeModel.spot[spot]!) { model.enter(hut) }
    }

    private func hotspot(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, action: @escaping () -> Void) -> some View {
        Color.white.opacity(0.001)
            .contentShape(RoundedRectangle(cornerRadius: 22))
            .onTapGesture(perform: action)
            .placed(x, y, w, h)
            .zIndex(6)
    }

    /// A hut's hanging sign, 112 wide, its bottom centre at (x, bottom), swaying about its top centre.
    private func sign(_ key: String, x: CGFloat, bottom: CGFloat, action: @escaping () -> Void) -> some View {
        let pic = CafeData.shared.sized("dk", "f", key)
        let w: CGFloat = 112
        let h = w * (pic?.aspect ?? 0.57)
        return SwayingSign(name: pic?.name ?? "")
            .frame(width: w, height: h)
            .shadow(color: Color(red: 60 / 255, green: 38 / 255, blue: 20 / 255).opacity(0.25), radius: 1, y: 3)
            .onTapGesture(perform: action)
            .standing(x, bottom, w, h)
            .zIndex(9)
    }

    /// You: your character, as tall as the depth there, with a soft shadow; a little hop while walking.
    private var me: some View {
        let h = CafeModel.height(at: model.pos.y)
        let picture = character.flatMap { Characters.named($0)?.picture(.front) } ?? "cf_spr_c2_you"
        let aspect = UIImage(named: picture).map { $0.size.width / max($0.size.height, 1) } ?? 0.72
        let w = h * aspect
        return TimelineView(.animation(paused: !model.walking)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let hop = model.walking ? -5 * abs(sin(t * .pi / 0.32)) : 0
            VStack(spacing: 0) {
                if let react = model.react {
                    CafeReact(text: react.text).id(react.id).padding(.bottom, 6)
                }
                CafeImage(name: picture)
                    .frame(width: w, height: h)
                    .offset(y: hop)
                    .background(alignment: .bottom) {
                        Ellipse().fill(Color(red: 70 / 255, green: 45 / 255, blue: 30 / 255).opacity(0.22))
                            .frame(width: w * 0.7, height: 9).offset(y: 3)
                    }
            }
        }
        .frame(width: max(w, 160), height: h + 60, alignment: .bottom)
        .position(x: model.pos.x, y: model.pos.y - (h + 60) / 2)
        .allowsHitTesting(false)
        .zIndex(model.pos.y > 506 ? 8 : 5)
    }
}

/// A hanging sign that sways ±1.5° every 3.2 s about its top centre.
private struct SwayingSign: View {
    let name: String
    @State private var left = false
    var body: some View {
        CafeImage(name: name)
            .rotationEffect(.degrees(left ? -1.5 : 1.5), anchor: .top)
            .onAppear { withAnimation(.easeInOut(duration: 3.2).repeatForever(autoreverses: true)) { left = true } }
    }
}

/// A hut's close-up until its screen is built: just its picture.
struct CafeHutPlaceholder: View {
    let background: String
    let title: String
    var body: some View {
        let aspect = UIImage(named: background).map { $0.size.height / max($0.size.width, 1) } ?? 812 / 375
        CafeImage(name: background)
            .frame(width: 375, height: 375 * aspect)
            .frame(width: 375, height: 812, alignment: .topLeading)
            .clipped()
    }
}
