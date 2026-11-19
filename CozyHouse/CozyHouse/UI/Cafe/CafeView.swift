import SwiftUI

/// Something you made at the café: a drink from the drinks hut or a bouquet from the greenhouse (the sim's bag items,
/// `kind: 'drink' | 'flowers'`). It's coded as the item itself, so a saved one reads like the sim's.
enum CafeGiftItem: Codable, Identifiable, Hashable {
    case drink(CafeDrink)
    case bouquet(CafeBouquet)

    var id: String {
        switch self {
        case .drink(let d): return d.id
        case .bouquet(let b): return b.id
        }
    }
    var kind: String {
        switch self {
        case .drink: return "drink"
        case .bouquet: return "flowers"
        }
    }
    var name: String {
        switch self {
        case .drink(let d): return d.name
        case .bouquet(let b): return b.name
        }
    }
    var cost: Int {
        switch self {
        case .drink(let d): return d.cost
        case .bouquet(let b): return b.cost
        }
    }
    /// Who made it (a player id).
    var by: String {
        switch self {
        case .drink(let d): return d.by
        case .bouquet(let b): return b.by
        }
    }
    var note: String {
        get {
            switch self {
            case .drink(let d): return d.note
            case .bouquet(let b): return b.note
            }
        }
        set {
            switch self {
            case .drink(var d): d.note = newValue; self = .drink(d)
            case .bouquet(var b): b.note = newValue; self = .bouquet(b)
            }
        }
    }

    private enum Keys: String, CodingKey { case kind }

    init(from decoder: Decoder) throws {
        let kind = try decoder.container(keyedBy: Keys.self).decodeIfPresent(String.self, forKey: .kind) ?? "drink"
        self = kind == "flowers" ? .bouquet(try CafeBouquet(from: decoder)) : .drink(try CafeDrink(from: decoder))
    }

    func encode(to encoder: Encoder) throws {
        switch self {
        case .drink(let d): try d.encode(to: encoder)
        case .bouquet(let b): try b.encode(to: encoder)
        }
    }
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
    /// Your café basket: what you made and kept, and gifts you saved for later. It's kept in your player doc
    /// (HouseStore.cafeBag), so it's still there next time.
    @Published var bag: [CafeGiftItem] = [] {
        didSet { if !loadingBag { store?.saveCafeBag(bag) } }
    }
    private var loadingBag = false
    /// When the basket last caught something (it bounces).
    @Published var basketBounce: Date?
    /// Secret recipes made at least once ("New recipe found!" the first time).
    var foundSecrets: Set<String> = []
    /// The drinks hut's counter (reset each time you walk in).
    let hut = CafeHutModel()
    /// The bouquet table (what's on it stays while you're in the café, like the sim's S.fl).
    let flowers = CafeFlowersModel()
    weak var store: HouseStore? {
        didSet {
            hut.store = store
            flowers.store = store
            loadingBag = true
            bag = store?.cafeBag ?? []
            loadingBag = false
        }
    }

    /// Where you stand to use each spot, and the zoom pivot of each hut (sim: `SPOT`, `HUTPT`).
    /// The two cottages layout (Shannon, 18 Nov: "two cottages", ChatGPT's layout D): the greenhouse on the left, the
    /// drinks cottage on the right, a stepping-stone path between them. You stand in front of a door or counter.
    /// The deck redrawn in the game's own style (Shannon, 19 Nov): the greenhouse on the left, the drinks booth on the
    /// right, a stepping-stone path between them, and the Shop's furniture in front. You stand in front of a booth.
    /// Second pass the same day: drawn like a player's own deck (thick dark outlines, flat shading, brown trunk), with
    /// the booths in the greenhouse close-up's colours. Same layout, so the spots barely moved.
    static let spot: [String: CGPoint] = ["drinks": CGPoint(x: 290, y: 380), "flowers": CGPoint(x: 148, y: 374)]
    static let hutPoint: [CafeScreen: CGPoint] = [.drinks: CGPoint(x: 290, y: 255), .flowers: CGPoint(x: 80, y: 262)]

    /// The furniture painted on the deck (bench, gingham pot, side table and fern, the two lantern posts, the café
    /// table, the pot by the right railing): you stop in front of it, or beside it near the bottom, never on it.
    static let furniture: [CGRect] = [
        CGRect(x: 0, y: 415, width: 135, height: 117), CGRect(x: 113, y: 420, width: 62, height: 80),
        CGRect(x: 218, y: 430, width: 132, height: 112), CGRect(x: 348, y: 384, width: 27, height: 140),
        CGRect(x: 46, y: 585, width: 72, height: 150), CGRect(x: 213, y: 612, width: 162, height: 125),
        CGRect(x: 348, y: 548, width: 27, height: 72),
    ]

    private var walkToken = 0
    private var toastToken = 0
    private var reactToken = 0
    private var blockToken = 0

    init() {
        hut.cafe = self
        flowers.cafe = self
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

    /// Taking a gift to a friend (Shannon, 19 Nov): after you pick them and tap Give, you're at their gift nook and drag
    /// it in yourself (CafeDelivery). It's sent when it lands.
    struct Delivery: Equatable {
        let item: CafeGiftItem
        let to: String
        let start: Date
        var landed: Date? = nil
        var leaving: Date? = nil
    }
    @Published var delivery: Delivery?

    /// The game takes it from here (Shannon, 19 Nov): you leave the café and you're in the friend's room, with their
    /// gift nook lit up (HouseView). False: they have no room (the pretend friends of debug builds), so it's put in
    /// right here instead (CafeDelivery).
    var takeToFriend: ((CafeGiftItem, String) -> Bool)?

    /// Give something you made to a friend: off to their gift nook, where you put it in.
    func give(_ item: CafeGiftItem, to friend: String, note: String) {
        var it = item
        it.note = note
        if takeToFriend?(it, friend) == true { return }
        Sound.play("sfx_door_open")
        delivery = Delivery(item: it, to: friend, start: Date())
    }

    /// It's in their nook: it leaves your bag and waits there until they open it (HouseStore.sendGift; 17 Nov). The
    /// doors close, then you're back in the café.
    func delivered() {
        guard var d = delivery, d.landed == nil else { return }
        Sound.play("deco_place")
        Haptics.success()
        d.landed = Date()
        delivery = d
        store?.sendGift(d.item, to: d.to)
        bag.removeAll { $0.id == d.item.id }
        let name = store?.giftFriendName(d.to) ?? "your friend"
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) { Sound.play("sfx_door_close") }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.7) { [weak self] in
            guard let self, var d = self.delivery else { return }
            d.leaving = Date()
            self.delivery = d
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                self?.delivery = nil
                self?.say("Your \(d.item.lowerName) is waiting in \(name)'s gift nook\u{00A0}♡")
            }
        }
    }

    func give(drink: CafeDrink, to friend: String, note: String) { give(.drink(drink), to: friend, note: note) }

    /// The basket: what's in it (opening it as a panel comes with the gift nook).
    func basketTapped() {
        Sound.play("ui_pop")
        let drinks = bag.filter { $0.kind == "drink" }.count, bouquets = bag.count - drinks
        guard !bag.isEmpty else {
            say("Your bag is empty. Make something at the drinks hut or the greenhouse.")
            return
        }
        var parts: [String] = []
        if drinks > 0 { parts.append("\(drinks) \(drinks == 1 ? "drink" : "drinks")") }
        if bouquets > 0 { parts.append("\(bouquets) \(bouquets == 1 ? "bouquet" : "bouquets")") }
        say("\(parts.joined(separator: " and ")) in your bag.")
    }

    /// The sim's `charH`: 52 px tall at y ≤ 330, 96 at y ≥ 660.
    static func height(at y: CGFloat) -> CGFloat { (52 + 44 * min(max((y - 330) / 330, 0), 1)).rounded() }

    // MARK: Walking (the sim's floorTap / walkTo)

    func floorTap(_ p: CGPoint) {
        guard !busy, p.y >= 120, p.y <= 722 else { return }
        var x = min(max(p.x, 22), 353)
        var y = min(max(p.y, 318), 712)
        // In front of the booths; only the stepping-stone path goes further back, toward the tree.
        if y < 372, !(x > 152 && x < 222) { y = 372 }
        for _ in 0..<2 {
            for b in Self.furniture where b.contains(CGPoint(x: x, y: y)) {
                if b.maxY + 4 <= 712 { y = b.maxY + 4 } else { x = b.midX > 187 ? b.minX - 30 : b.maxX + 30 }
            }
        }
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
        if hut == .flowers { flowers.settle() }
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
    /// Give: take it to the friend's room (HouseView). Returns false if they have no room.
    var onDeliver: ((CafeGiftItem, String) -> Bool)? = nil

    var body: some View {
        ZStack {
            board
            TravelOverlay()
        }
    }

    private var board: some View {
        CafeBoard {
            ZStack(alignment: .topLeading) {
                screenView
                hud
                if model.screen == .drinks { CafeHutOverlay(hut: model.hut, model: model) }
                if model.screen == .flowers { CafeFlowersOverlay(fl: model.flowers, model: model) }
                if let d = model.delivery {
                    CafeDelivery(item: d.item, to: d.to, start: d.start, landed: d.landed, leaving: d.leaving) { model.delivered() }
                        .transition(.identity)
                }
                CafeToast(text: model.toast)
            }
            .allowsHitTesting(!model.busy)
        }
        .onAppear {
            model.store = store
            model.hut.store = store
            model.takeToFriend = onDeliver
            // get the loading screen's pictures ready now, so it shows at once after Give (Shannon, 19 Nov)
            TreeLoadingBackdrop.prepare()
            let look = store.displayLook(of: store.uid)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { _ = AvatarArt.image(look, look.preset != nil ? .right : .front) }
        }
        // What friends did with your gifts, while you're here.
        .onChange(of: store.giftNewsNow?.id) { _, _ in
            if let news = store.giftNewsNow { Sound.play("ui_found"); model.say(news.text) }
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
                Group {
                    if CafeHutModel.p3 {
                        CafeDrinksHutP3(hut: model.hut, character: character)       // Shannon, 19 Nov
                    } else {
                        CafeDrinksHut(hut: model.hut, character: character)
                    }
                }
                    .transition(.asymmetric(insertion: .scale(scale: 0.45, anchor: unit).combined(with: .opacity),
                                            removal: .scale(scale: 0.42, anchor: unit).combined(with: .opacity)))
            case .flowers:
                CafeFlowersTable(fl: model.flowers)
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
            CafeSign(title: "Flowers", subtitle: "The greenhouse")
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
            hotspot(205, 148, 168, 222, label: "Drinks") { goIn("drinks", .drinks) }
            hotspot(0, 150, 168, 215, label: "Flowers") { goIn("flowers", .flowers) }
            sign("sign_drinks", x: 290, bottom: 166) { goIn("drinks", .drinks) }
            sign("sign_flowers", x: 84, bottom: 172) { goIn("flowers", .flowers) }
            me
        }
        .frame(width: 375, height: 812, alignment: .topLeading)
    }

    private func goIn(_ spot: String, _ hut: CafeScreen) {
        model.walk(to: CafeModel.spot[spot]!) { model.enter(hut) }
    }

    private func hotspot(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, label: String,
                         action: @escaping () -> Void) -> some View {
        Color.white.opacity(0.001)
            .contentShape(RoundedRectangle(cornerRadius: 22))
            .onTapGesture(perform: action)
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isButton)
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
        .zIndex(8)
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
