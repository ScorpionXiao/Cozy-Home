import SwiftUI
import SpriteKit

/// The main game screen (portrait), laid out like Shannon's treehouse v3 demo.
/// Starts on the tree; tap a room to climb in.
///
/// The tree or the room picture fills the whole screen. On top of it: the back button, the name
/// sign and your coins; the bottom tabs Store · Tree · Activities; and two sheets that slide up
/// from the bottom: Decorate (a short tray, so the room stays visible) and the Store.
struct HouseView: View {
    @EnvironmentObject var store: HouseStore
    @StateObject private var holder = SceneHolder()
    @State private var selectedID: String?
    @State private var selectionAnchor: CGPoint?
    @State private var showSettings = false
    @State private var showHouses = false
    @State private var showStore = false
    @State private var showInvite = false
    @State private var decorating = false
    @State private var trayTab = TrayTab.furniture
    @State private var comingSoon: Tab?
    @State private var showActivities = false
    @State private var showBoard = false                      // the big deck's task board (TaskBoardView)
    @State private var pointedChore: String?                  // the chore Activities brought you here for (it bobs)
    @State private var placedChores: Set<String> = []          // chores standing in the room as props (RoomScene)
    @State private var showStars = false                       // the stars board (the sign on the big deck)
    @AppStorage("taskBoardOpened") private var taskBoardOpened = false   // until then a hand taps at the board
    @AppStorage("starsBoardOpened") private var starsBoardOpened = false // the same for the stars sign
    @State private var shopAisle: String? = nil           // where the Shop drawer was (aisle, piece): it reopens there
    @State private var shopScroll: String? = nil
    @State private var tryingFromShop = false             // ✕ on a piece being tried opens the Shop again
    @State private var tryOnSpot: Int?                     // terraces: the empty spot tapped to open the Shop
    // The Shop drawer can be pulled down to look at the room and pulled back up (Shannon, 16 Nov).
    @State private var shopHeight: CGFloat = 260          // the drawer's full height, measured
    @State private var shopCollapsed = false              // pulled down: only its top bar shows
    @State private var shopDrag: CGFloat = 0              // how far the finger has it pulled right now
    @State private var toast: String?          // the message on screen for a moment (see statusText)
    @State private var playing: Chore?          // the mini-game on screen
    @ObservedObject private var miniGames = MiniGames.shared
    @State private var spaceTrial: Treehouse.Kind?        // a space from the Shop, shown on your deck on the tree
    @State private var spaceSparkle: Date?                  // when the space you just got started sparkling
    @State private var coinFlight: CoinFlight?               // chore coins flying into the coin pill
    @State private var coinsShown: Int?                       // what the pill shows while they land (nil: your coins)
    @State private var coinLanded = 0                         // bumps the pill as each coin lands
    @State private var coinPillFrame: CGRect = .zero
    @State private var arrivedHome = false                   // a new player was taken into their own room
    @State private var showBeginHint = false                  // "Tap anywhere to begin" (the guide's step 0)
    @State private var guidePaused = false                    // the guide card waits while a purchase plays out
    @State private var roomOrigin: CGPoint = .zero            // the room view's top left on screen (global points)
    @State private var spaceTrialSpot: CGRect?                // the space being tried on the tree (global points)
    @State private var leaveToTry: LeaveToTry?                // a Shop pick in a room you can't decorate: asked first
    // The gift nook (Shannon, 17 Nov): where it is in the room, and its close-up (zooming in or out, or open).
    @State private var nookFrame: CGRect?                     // the room view's coordinates
    @State private var nookZoom: NookZoom?
    @State private var nookT: Double = 0                      // 0 = the room, 1 = the close-up
    // Taking a café gift to a friend (Shannon, 19 Nov): Give takes you to their room, their nook glows, you tap it and
    // drag the gift in.
    @State private var nookDrop: NookDropState?
    @StateObject private var nookModel = GiftNookModel()
    @StateObject private var scrap = ScrapbookStore()          // the scrapbook's drawings (Scrapbook/)
    @State private var scrapSession: ScrapbookSession?        // the scrapbook page on screen, with what it shows
    @State private var scrapReady = false                      // the page has started (until then: a way out)

    /// Something picked in the Shop that you'd have to leave this room to try (by id).
    private enum LeaveToTry: Equatable { case piece(String), space(String) }

    /// Coins from a finished chore, on their way to the pill.
    private struct CoinFlight: Identifiable {
        let id = UUID()
        let from: CGPoint                                    // screen points
        var spendTo: CGPoint? = nil                          // set: coins leave the pill for this point (a purchase)
        let count: Int
        let start: Date
    }

    enum Tab: String, Identifiable {
        case store = "Store", tree = "Tree", activities = "Activities"
        var id: String { rawValue }
        var icon: String {
            switch self {
            case .store: return "bag"
            case .tree: return "tree"
            case .activities: return "checklist"
            }
        }
    }

    enum TrayTab: String { case furniture = "Furniture", space = "Space" }

    private let ink = TH.brown
    private let wood = TH.honey
    private let cream = TH.card
    private let accent = TH.brown

    var body: some View {
        // Split in parts so the compiler can type-check it in reasonable time (Xcode, 18 Nov).
        withSheets(screen)
        .onChange(of: musicTrack, initial: true) { _, track in Sound.music(track) }
        .onAppear { arriveHome() }
        .onChange(of: store.rooms.count) { _, _ in arriveHome() }      // the room may still be on its way
        .onAppear { connectScene() }
        #if DEBUG
        .task { await nookDemo() }
        #endif
        .onChange(of: showStore) { _, open in
            if !open { tryOnSpot = nil }
            shopCollapsed = false              // it always opens all the way
            shopDrag = 0
        }
        .onChange(of: decorating) { _, on in
            store.setDecorating(on)
            if !on, store.tryOn != nil { store.cancelTryOn() }      // left Decorate without buying
        }
        .onChange(of: store.status) { _, message in showToast(message) }
        // What friends did with your gifts (the café shows it itself while it's open).
        .onChange(of: store.giftNewsNow?.id) { _, _ in
            guard let news = store.giftNewsNow, !store.inCafe else { return }
            Haptics.light()
            Sound.play("ui_found")
            if nookZoom != nil { nookModel.say(news.text) } else { showToast(news.text) }
        }
        .onChange(of: store.rewardsWaiting) { _, n in holder.scene.taskBoardDot = n > 0 }
        .onChange(of: starsSignKey, initial: true) { _, _ in holder.scene.starsSignImage = starsSignImage() }
        .animation(.easeOut(duration: 0.25), value: toast)
        .onChange(of: store.purchases) { _, _ in
            // Guide step 1 done: bought something (a bed, most likely). No reward (Shannon, 16 Nov: after buying, the
            // coins should go down, not up). Nothing is dimmed while the coins leave the pill and the piece hops;
            // then step 2, clearing the "Bought the …" message, which would sit under step 2's card.
            guard store.coachStep == 1 else { return }
            store.setCoachStep(2)
            guidePaused = true
            let bought = store.status
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
                if toast == bought { toast = nil }
                guidePaused = false
            }
        }
        .onChange(of: store.currentRoomID) { _, id in
            if nookZoom != nil { nookZoom = nil; nookT = 0; nookDrop = nil; nookModel.leave() }
            // Left the room Activities brought you to: its chore stops bobbing.
            if let pointed = pointedChore, !store.readyChores(in: id ?? "").contains(where: { $0.id == pointed }) {
                pointedChore = nil
            }
            if id != nil, spaceTrial != nil { spaceTrial = nil }     // went into a room: the space wasn't bought
            // A piece being tried on stays selected when the Store took you into your room for it
            // (the scene has already worked out where its X and check go).
            if selectedID != HouseStore.tryOnID || store.tryOn == nil {
                selectedID = nil
                selectionAnchor = nil
            }
            // Guide step 3: made it into a shared space.
            if store.coachStep == 2, store.currentRoom?.kind == .shared { store.setCoachStep(3) }
        }
    }

    /// Everything on screen: the tree or a room, the bars, the Shop, the trays, the games and their overlays.
    private var screen: some View {
        ZStack(alignment: .bottom) {
            // The tree or the room, edge to edge.
            ZStack {
                if let room = store.currentRoom {
                    sceneView(room)
                        // into the gift nook: the room moves in on its nook (s = 1: no zoom)
                        .modifier(NookZoomEffect(t: nookT, s: nookZoom?.s ?? 1, anchor: nookZoom?.anchor ?? .center))
                        .offset(y: -roomLift)        // the room moves up while the Shop is open, so the floor shows
                        .transition(.scale(scale: 0.92).combined(with: .opacity))
                } else {
                    HouseOverviewView(onEnter: { room in
                                          decorating = false          // the tree's Decorate (spaces) closes on the way in
                                          // The café is Shannon's café sim for the beta (17 Nov); its chores still use the room.
                                          if room.id == "cafe" { store.inCafe = true } else { store.enterRoom(room.id) }
                                      },
                                      onInvite: { showInvite = true },
                                      trial: spaceTrial.flatMap { kind in myRoom.map { (kind, $0.id) } },
                                      focusRoomID: decorating ? myRoom?.id : nil,
                                      sparkleRoomID: spaceSparkle == nil ? nil : myRoom?.id,
                                      sparkleStart: spaceSparkle,
                                      onCancelTrial: cancelSpaceTrial,
                                      onConfirmTrial: confirmSpaceTrial,
                                      onTrialSpot: { spaceTrialSpot = $0 })
                        .transition(.opacity)
                }
            }
            .ignoresSafeArea()
            .animation(.easeInOut(duration: 0.25), value: store.currentRoomID)
            .accessibilityHidden(nookZoom != nil)

            // Top bar and floating buttons (they step aside while shopping, like the demo).
            hud
                .allowsHitTesting(!showStore)
                .accessibilityHidden(nookZoom != nil)

            // Loading the next place: over everything until it's drawn.
            TravelOverlay()
                .zIndex(30)

            // Your gift nook up close, over the room (it zooms in from the nook on the wall).
            if let zoom = nookZoom {
                if let drop = nookDrop, let c = store.carrying {
                    NookDropView(carried: c, drop: drop, zoom: zoom, t: nookT, onLand: landedInNook)
                        .zIndex(7)
                } else {
                    GiftNookView(model: nookModel, zoom: zoom, t: nookT, onBack: closeNook)
                        .zIndex(7)
                }
            }

            // The chores waiting in this room, bottom left: tap one to play it.
            roomChoresLayer

            // The first-steps guide for new players when nothing is spotlit: above the tabs on the tree, under the
            // name sign in a room. (With a spotlight, the card comes with the overlay below.)
            // The guide's first moment (Shannon, 16 Nov): a new player is in their furnished room with nothing in the
            // way; one tap anywhere starts the steps.
            if guideWaitingForTap {
                Color.white.opacity(0.001)
                    .ignoresSafeArea()
                    .onTapGesture {
                        Haptics.light()
                        Sound.play("ui_coach")
                        store.setCoachStep(1)
                    }
                    .overlay(alignment: .bottomLeading) {
                        if showBeginHint {
                            HStack(spacing: 7) {
                                Image(systemName: "hand.tap.fill").font(.system(size: 15, weight: .bold))
                                Text("Tap anywhere to begin").font(OB.title(15))
                            }
                            .foregroundStyle(TH.brown)
                            .padding(.horizontal, 14).frame(height: 40)
                            .background(Capsule().fill(TH.card).shadow(color: TH.shadow, radius: 6, y: 3))
                            .overlay(Capsule().strokeBorder(TH.honey, lineWidth: 2))
                            .padding(.leading, 16).padding(.bottom, 24)
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                            .allowsHitTesting(false)
                        }
                    }
                    .task {
                        // give the room a moment to be seen first
                        try? await Task.sleep(nanoseconds: 1_400_000_000)
                        withAnimation(.easeOut(duration: 0.4)) { showBeginHint = true }
                    }
                    .zIndex(9)
            }

            if let coach, coach.target == nil {
                coachCard(coach)
                    .padding(.horizontal, 12)
                    .padding(.top, 104)
                    .padding(.bottom, 130)              // clear of Shop and Decorate
                    .frame(maxHeight: .infinity, alignment: store.currentRoom == nil ? .bottom : .top)
                    .transition(.opacity)
            }

            if showStore {
                // Tapping the room closes the Shop (it slides back down).
                Color.white.opacity(0.001)
                    .ignoresSafeArea()
                    .onTapGesture { closeShop() }
            }
            // The Shop: a short drawer, so the room stays in view (and the room moves up above it). Only the drawer
            // slides in and out, so it glides by its own height instead of a whole screen's (Shannon, 16 Nov: tapping
            // outside made it vanish). Drag it down to see the room; drag or tap its top bar to bring it back.
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                if showStore {
                    StoreView(onClose: { closeShop(sound: false) }, onTryOn: { def in askOrTry(.piece(def.id)) },
                              onTrySpace: { kind in askOrTry(.space(kind.id)) },
                              terraces: store.currentRoom.map(Treehouse.isTerraces) ?? false,
                              aisle: $shopAisle, scrolledTo: $shopScroll)
                        .environmentObject(store)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { shopHeight = $0 }
                        .overlay(alignment: .top) {
                            if shopCollapsed {
                                // Pulled down: tap the top bar to bring the drawer back (the ✕ stays tappable).
                                Color.white.opacity(0.001)
                                    .frame(height: Self.shopPeek)
                                    .padding(.trailing, 64)
                                    .onTapGesture { setShopCollapsed(false) }
                            }
                        }
                        .offset(y: shopOffset)
                        .simultaneousGesture(shopDragGesture)
                        .transition(.move(edge: .bottom))
                }
            }

            // Leaving a friend's deck to try something from the Shop: asked first (Shannon, 17 Nov).
            if let pick = leaveToTry {
                Color.black.opacity(0.18)
                    .ignoresSafeArea()
                    .onTapGesture { withAnimation(.easeOut(duration: 0.2)) { leaveToTry = nil } }
                    .transition(.opacity)
                    .zIndex(8)
                leaveCard(pick)
                    .padding(.horizontal, 24)
                    .frame(maxHeight: .infinity, alignment: .center)
                    .transition(.scale(scale: 0.94).combined(with: .opacity))
                    .zIndex(9)
            }

            // The Decorate tray (not while a piece from the Shop is being tried: then it's just the piece, ✕ and ✓).
            if let room = store.currentRoom, decorating, store.canEdit(room), store.tryOn == nil {
                decorateSheet(room)
                    .transition(.move(edge: .bottom))
            } else if store.currentRoom == nil, decorating, let mine = myRoom, spaceTrial == nil {
                // On the tree, Decorate only switches the space on your own deck (Shannon, 17 Nov): furniture stays
                // locked until you go in.
                decorateSheet(mine, onTree: true)
                    .transition(.move(edge: .bottom))
            }

            // The Activities mini-games, over everything (the page draws its own dim background). Always here so the
            // games page is loaded before the first chore; it only shows and takes touches while a game is on.
            MiniGameLayer()
                .ignoresSafeArea()
                .allowsHitTesting(miniGames.showing)
                .accessibilityHidden(!miniGames.showing)
                .zIndex(10)

            // A level just reached: what it unlocked in the Shop (after the chore's coins have landed).
            levelUpLayer
                .zIndex(12)

            // Chore coins flying from the done card into the coin pill; or, after buying, coins leaving the pill for
            // what was bought.
            if let flight = coinFlight {
                GeometryReader { geo in
                    let origin = geo.frame(in: .global).origin
                    let pill = CGPoint(x: coinPillFrame.minX + 22 - origin.x, y: coinPillFrame.midY - origin.y)
                    if let to = flight.spendTo {
                        SpendingCoins(from: pill, to: CGPoint(x: to.x - origin.x, y: to.y - origin.y),
                                      count: flight.count, start: flight.start)
                    } else {
                        FlyingCoins(from: CGPoint(x: flight.from.x - origin.x, y: flight.from.y - origin.y),
                                    to: pill, count: flight.count, start: flight.start)
                    }
                }
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .zIndex(11)
            }
        }
        .overlayPreferenceValue(SpotlightKey.self) { anchors in
            if let coach, let target = coach.target {
                GeometryReader { proxy in
                    if let anchor = anchors[target] {
                        let back = target == "back" ? [] : anchors["back"].map { [proxy[$0]] } ?? []
                        SpotlightOverlay(hole: proxy[anchor], passThrough: back) { coachCard(coach) }
                    } else {
                        // The thing to spotlight isn't on screen yet: just the card.
                        coachCard(coach)
                            .padding(.horizontal, 12)
                            .frame(maxHeight: .infinity, alignment: .center)
                    }
                }
                .ignoresSafeArea()
                .transition(.opacity)
            }
        }
        .animation(.spring(response: 0.36, dampingFraction: 0.9), value: showStore)
        .animation(.easeOut(duration: 0.25), value: decorating)
        .animation(.easeOut(duration: 0.25), value: store.coachStep)
        .animation(.easeOut(duration: 0.2), value: coach?.target)
        .animation(.easeOut(duration: 0.25), value: playing?.id)
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: store.levelUp)
        .background(TH.page.ignoresSafeArea())
    }

    @ViewBuilder
    private var roomChoresLayer: some View {
        if let room = store.currentRoom, !decorating, !showStore, playing == nil, store.tryOn == nil,
           !GameConfig.cleanUI {
            roomChores(room)
                .padding(.leading, 12).padding(.bottom, 10)
                .frame(maxWidth: .infinity, alignment: .bottomLeading)
                .transition(.opacity)
        }
    }

    @ViewBuilder
    private var levelUpLayer: some View {
        if let level = store.levelUp, playing == nil, coinFlight == nil {
            ZStack {
                Color.black.opacity(0.22)
                    .ignoresSafeArea()
                    .onTapGesture { store.levelUp = nil }
                    .transition(.opacity)
                LevelUpCard(level: level,
                            onShop: { store.levelUp = nil; openShop(newAt: level) },
                            onClose: { store.levelUp = nil })
                    .frame(maxHeight: .infinity, alignment: .center)
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
            }
            .zIndex(12)
        }
    }

    /// The café, the sheets (settings, invite, task board, stars board, Activities...).
    private func withSheets<Content: View>(_ content: Content) -> some View {
        content
        .fullScreenCover(item: $scrapSession) { session in
            ZStack(alignment: .topLeading) {
                ScrapbookView(payload: session.payload, onMessage: { type, body in scrapMessage(type, body) })
                    .ignoresSafeArea()
                if !scrapReady {
                    // A way out if the page doesn't start (it has its own back buttons once it has).
                    Button { scrapSession = nil } label: {
                        Image(systemName: "xmark").font(.system(size: 14, weight: .bold))
                            .foregroundStyle(TH.brown)
                            .frame(width: 38, height: 38)
                            .background(Circle().fill(TH.card))
                    }
                    .padding(.leading, 18).padding(.top, 8)
                    .accessibilityLabel("Close the scrapbook")
                }
            }
            .presentationBackground(session.screen.overRoom ? Color.clear : Color(hex: "#C98A55"))
        }
        .onChange(of: store.house?.id, initial: true) { _, code in
            scrap.open(house: code, uid: store.uid, store: store)
        }
        .fullScreenCover(isPresented: $store.inCafe) {
            // The native café (17 Nov; Shannon). The HTML sim (CafeSimView) is kept until everything is ported.
            CafeView(character: store.myLook?.character, onClose: {
                Sound.play("sfx_door_close")
                store.inCafe = false
            }, onDeliver: { item, friend in takeToFriend(item, to: friend) })
            .environmentObject(store)
            .ignoresSafeArea()
        }
        .sheet(isPresented: $showSettings) {
            HouseSettingsView().environmentObject(store)
        }
        .sheet(isPresented: $showHouses) {
            LobbyView(onDone: { showHouses = false }).environmentObject(store)
        }
        .sheet(isPresented: $showInvite) {
            InviteSheet(onCopied: { showInvite = false })
                .environmentObject(store)
        }
        .sheet(isPresented: $showBoard) {
            // The painted board is both the task board and the scrapbook's noticeboard (Mia, 18 Nov): the task board
            // opens, with a way to the noticeboard's drawings at its top.
            TaskBoardView(onClose: { showBoard = false }, noticeboard: noticeboardTag, onNoticeboard: {
                showBoard = false
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 350_000_000)     // after the task board has slid away
                    scrapProp("board")
                }
            })
                .environmentObject(store)
                .onAppear { taskBoardOpened = true; holder.scene.taskBoardHint = false }
        }
        .sheet(isPresented: $showStars) {
            StarsBoardView(onClose: { showStars = false })
                .environmentObject(store)
                .onAppear { starsBoardOpened = true; holder.scene.starsBoardHint = false }
        }
        .sheet(isPresented: $showActivities) {
            ActivitiesSheet(onBoard: {
                showActivities = false
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 350_000_000)     // after the Activities sheet has gone
                    showBoard = true
                }
            }, onPlay: { chore in
                // Activities only takes you to the chore's room (Rumik, 18 Nov); the chore itself is tapped there.
                showActivities = false
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 300_000_000)      // after the sheet has slid away
                    goToChore(chore)
                }
            })
            .environmentObject(store)
        }
        .sheet(item: $comingSoon) { tab in
            VStack(spacing: 10) {
                Image(systemName: tab.icon)
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(TH.brown)
                    .frame(width: 76, height: 76)
                    .background(Circle().fill(TH.card))
                    .overlay(Circle().strokeBorder(TH.honey, lineWidth: 2))
                Text(tab.rawValue).font(OB.title(26)).foregroundStyle(TH.brown)
                Text("Coming soon.").font(OB.text(15)).foregroundStyle(TH.soft)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .presentationDetents([.medium])
            .presentationBackground(TH.panel)
        }
    }

    /// What the room scene tells the screen (taps, moves, the board, the sign, the chores).
    private func connectScene() {
            holder.scene.onSelect = { id in selectedID = id }
            holder.scene.onMove = { item, origin, surface in
                if item.id == HouseStore.tryOnID {
                    store.moveTryOn(to: origin, on: surface)
                } else {
                    store.moveItem(item, to: origin, on: surface)
                }
            }
            holder.scene.onSelectionAnchor = { point in selectionAnchor = point }
            holder.scene.onNookFrame = { frame in nookFrame = frame }
            holder.scene.onTapNook = { _ in tappedNook() }
            // The notice board painted on the big deck's trunk opens the task board.
            holder.scene.onTaskBoard = {
                guard !decorating, store.tryOn == nil else { return }
                Sound.play("ui_sheet_up")
                showStore = false
                showBoard = true
            }
            holder.scene.taskBoardDot = store.rewardsWaiting > 0
            holder.scene.taskBoardHint = !taskBoardOpened
            holder.scene.starsBoardHint = !starsBoardOpened
            // The stars sign on the big deck: this week's stars (only there).
            holder.scene.onStarsSign = {
                guard !decorating, store.tryOn == nil else { return }
                Sound.play("ui_sheet_up")
                showStore = false
                showStars = true
            }
            // A chore's prop in the room: play it.
            holder.scene.onChore = { id in
                guard !decorating, playing == nil,
                      let chore = store.readyChores(in: store.currentRoomID).first(where: { $0.id == id }) else { return }
                pointedChore = nil
                miniGames.prepare()
                play(chore)
            }
            holder.scene.onChoresPlaced = { ids in placedChores = ids }
            holder.scene.onProp = { prop in scrapProp(prop) }
            // Terraces: an empty spot's + opens the Shop's group sets; the one you pick goes in that spot.
            holder.scene.onEmptySpot = { spot in
                tryOnSpot = spot
                decorating = false
                selectedID = nil
                selectionAnchor = nil
                shopAisle = Treehouse.groupSetsAisle
                shopScroll = nil
                Sound.play("ui_sheet_up")
                showStore = true
            }
    }

    // MARK: - The scrapbook (Scrapbook/)

    /// The noticeboard's pages and new ones, for the task board's link to it (nil: no pages yet).
    private var noticeboardTag: BoardTag? {
        guard let deck = store.rooms.first(where: { $0.id == store.bigDeckRoomID }) else { return nil }
        return scrap.extras(for: deck).board
    }

    private func openScrapbook(_ screen: ScrapbookScreen) {
        scrapReady = false
        Sound.play("ui_sheet_up")
        scrapSession = ScrapbookSession(screen: screen, payload: ScrapbookView.payload(for: screen, store: store, scrap: scrap))
    }

    /// New drawings in your gift nook (they share the glass-door nook with café gifts).
    private var newDrawingsWaiting: Int { scrap.gifts(for: store.uid).filter { !$0.opened }.count }

    /// Tapped in a room: the pile of papers or the noticeboard on the big deck, a gift nook, a hung drawing.
    private func scrapProp(_ prop: String) {
        guard let room = store.currentRoom, !decorating else { return }
        Haptics.light()
        switch prop {
        case "scrapbook":
            openScrapbook(.craft)
        case "board":
            scrap.markBoardSeen()
            openScrapbook(.board)
        case "nook":
            openScrapbook(.nook(owner: room.ownerID))
        default:
            guard prop.hasPrefix("hung:") else { return }
            if room.ownerID == store.uid {
                openScrapbook(.things(selected: String(prop.dropFirst(5))))
            } else {
                store.status = "\(store.house?.name(of: room.ownerID) ?? "They") saved this drawing and hung it up."
            }
        }
    }

    /// What the player did in the scrapbook page.
    private func scrapMessage(_ type: String, _ body: [String: Any]) {
        let id = body["id"] as? String ?? ""
        switch type {
        case "ready":
            scrapReady = true
        case "close":
            Sound.play("sfx_door_close")
            scrapSession = nil
        case "pin":
            if let image = ScrapbookView.imageData(body["image"]) { scrap.pin(image) }
            scrapSession = nil
            Haptics.success()
            Sound.play("deco_place")
            store.status = "Pinned to the noticeboard for 72 hours!"
        case "thingPin":
            scrap.pinKeepsake(id)
            scrapSession = nil
            Haptics.success()
            store.status = "Pinned to the noticeboard again, for 72 hours!"
        case "give":
            // Like a drink from the café: you take it to their room yourself, and leave it in their gift nook.
            guard let image = ScrapbookView.imageData(body["image"]), let to = body["to"] as? String else { return }
            scrap.startCarry(image, to: to, keepsakeID: body["keepsake"] as? String)
            scrapSession = nil
            decorating = false
            showStore = false
            store.enterRoom(GameConfig.bedroomID(for: to))
            let name = store.house?.name(of: to) ?? "Your friend"
            store.status = "At \(name)'s room. Tap their gift nook to leave your drawing."
        case "deliver":
            let to = scrap.deliver(note: body["note"] as? String ?? "")
            scrapSession = nil
            Haptics.success()
            Sound.play("deco_place")
            if let to { store.status = "\(store.house?.name(of: to) ?? "They") will find it when they come home ♡" }
        case "opened":
            scrap.markOpened(id)
        case "keep":
            scrap.keep(id, hang: false)
        case "hang":
            scrap.keep(id, hang: true)
            scrapSession = nil
            Haptics.success()
            store.status = "Saved to your things and hung up in your room."
        case "saveCopy":
            scrap.saveCopy(id)
        case "thingHang":
            scrap.setHung(id, body["hung"] as? Bool ?? false)
        default:
            break
        }
    }

    // MARK: - First steps (the guide, with a spotlight on what to tap)

    /// What the guide says right now, and what it spotlights (nil = nothing dimmed, everything works).
    private struct Coach: Equatable {
        let step: Int
        let title: String
        let detail: String
        var target: String? = nil
        var button: String? = nil
    }

    private var myRoom: Room? { store.rooms.first { $0.id == GameConfig.bedroomID(for: store.uid) } }
    private var inMyRoom: Bool { store.currentRoomID != nil && store.currentRoomID == myRoom?.id }

    /// The guide's step 0: waiting for the player's first tap (nothing dimmed, the room in full view).
    private var guideWaitingForTap: Bool {
        store.coachStep == 0 && !showStore && !showInvite && !showSettings && !showHouses && !showActivities && !showBoard
            && playing == nil && spaceTrial == nil
    }

    /// A new player (the guide at its start) goes straight into their own room, already furnished, rather than
    /// the tree (Shannon, 16 Nov: it feels more personal). Once per visit to the game screen.
    private func arriveHome() {
        guard !arrivedHome, store.coachStep == 0, store.currentRoomID == nil, let room = myRoom else { return }
        arrivedHome = true
        store.enterRoom(room.id)
    }

    /// The card's position in the three steps (0-2); `store.coachStep` is 1-3 once the guide has started.
    private var coach: Coach? {
        guard let step = store.coachStep, step >= 1, !showStore, !showInvite, !showSettings, !showHouses, !showActivities,
              !showBoard, !showStars, store.levelUp == nil,
              playing == nil, spaceTrial == nil, spaceSparkle == nil, !guidePaused, coinFlight == nil else { return nil }
        let label = myRoom.map { Treehouse.label(for: $0) } ?? "room"
        switch step {
        case 1:
            let title = "Make it yours"
            if let tryOn = store.tryOn {
                return Coach(step: 0, title: "Like it?",
                             detail: "Drag it where you like, then tap the green check to buy it for \(tryOn.definition.price) coins, or the red X to put it back.")
            }
            if decorating {
                return Coach(step: 0, title: title, detail: "Tap the green check to finish decorating first.")
            }
            return Coach(step: 0, title: title,
                         detail: "Your \(label) has no bed yet. Find one you like at the Shop.", target: "storeTab")
        case 2:
            let title = "Shared spaces are for everyone"
            if store.currentRoom != nil {
                if decorating {
                    return Coach(step: 1, title: title, detail: "Tap the green check to finish decorating first.")
                }
                return Coach(step: 1, title: title,
                             detail: "Your friends' rooms are theirs to decorate, but some spaces belong to everyone. Head back to the tree.",
                             target: "back")
            }
            return Coach(step: 1, title: title,
                         detail: "Anyone in your treehouse can decorate the big deck. Tap it to go in.",
                         target: "room-" + store.bigDeckRoomID)
        default:
            return Coach(step: 2, title: "You can decorate here too!",
                         detail: "The big deck, the café and the reading nook are shared. A friend's room has a lock until they let you in.",
                         button: "Got it")
        }
    }

    private func coachCard(_ coach: Coach) -> some View {
        CoachCard(step: coach.step, title: coach.title, detail: coach.detail, button: coach.button) {
            Sound.play("ui_save")
            store.setCoachStep(4)       // "Got it" closes the guide for good
        }
    }

    // MARK: - Activities

    /// A chore from the Activities list: only go to its room. The chore waits there, bottom left, and bobs until tapped.
    private func goToChore(_ chore: Chore) {
        decorating = false
        selectedID = nil
        showStore = false
        if store.currentRoomID != chore.roomID {
            Sound.play("sfx_door_open")
            store.enterRoom(chore.roomID)
        }
        pointedChore = chore.id
    }

    /// The chores waiting in this room, as small cards at the bottom left (Rumik, 18 Nov: Activities takes you to the
    /// room, then you tap the chore in the room). Checked every 30 s, like the Activities list.
    private func roomChores(_ room: Room) -> some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            // Chores that couldn't find a free square stand here as cards; the rest are props in the room.
            let here = store.readyChores(in: room.id, at: context.date).filter { !placedChores.contains($0.id) }
            VStack(alignment: .leading, spacing: 8) {
                ForEach(here) { chore in roomChoreCard(chore) }
            }
            .animation(.easeOut(duration: 0.25), value: here.map(\.id))
        }
    }

    private func roomChoreCard(_ chore: Chore) -> some View {
        let pointed = pointedChore == chore.id
        return Button {
            Haptics.light()
            pointedChore = nil
            miniGames.prepare()
            play(chore)
        } label: {
            HStack(spacing: 9) {
                Group {
                    if let image = NodeFactory.image(named: "chore_" + chore.game.id) {
                        Image(uiImage: image).resizable().scaledToFit().padding(4)
                    } else {
                        Image(systemName: "sparkles").font(.system(size: 16, weight: .bold))
                    }
                }
                .frame(width: 38, height: 38)
                .background(Circle().fill(TH.panel))
                .overlay(alignment: .topTrailing) {
                    Circle().fill(TH.alert).frame(width: 12, height: 12)          // "needs you"
                        .overlay(Circle().strokeBorder(TH.card, lineWidth: 2))
                        .offset(x: 2, y: -2)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(chore.name).font(OB.title(14)).lineLimit(1)
                    HStack(spacing: 3) {
                        CoinDot(size: 11)
                        Text("+\(chore.reward)").font(OB.text(11.5)).foregroundStyle(TH.soft)
                    }
                }
                Image(systemName: "play.fill").font(.system(size: 11, weight: .bold))
                    .foregroundStyle(TH.butter)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(TH.brown))
            }
            .foregroundStyle(TH.brown)
            .padding(.leading, 6).padding(.trailing, 8).padding(.vertical, 6)
            .frame(maxWidth: 250, alignment: .leading)
            .background(Capsule().fill(TH.card).shadow(color: TH.shadow, radius: 8, y: 4))
            .overlay(Capsule().strokeBorder(pointed ? TH.brown : TH.honey, lineWidth: pointed ? 2.5 : 2))
            .phaseAnimator(pointed ? [0, 1] : [0]) { card, phase in
                card.offset(y: phase == 1 ? -5 : 0)                               // the one you came for bobs
            } animation: { _ in .easeInOut(duration: 0.5) }
        }
        .buttonStyle(PressStyleButton())
        .accessibilityLabel("\(chore.name), \(chore.reward) coins. Play")
    }

    /// Play a chore (tapped in its room): go there first if needed, then the game.
    private func play(_ chore: Chore) {
        decorating = false
        selectedID = nil
        showStore = false
        if store.currentRoomID != chore.roomID {
            store.enterRoom(chore.roomID)
            // The room fades in (0.25 s), then the game window pops in over it.
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 380_000_000)
                startGame(chore)
            }
        } else {
            startGame(chore)
        }
    }

    private func startGame(_ chore: Chore) {
        Sound.play("ui_sheet_up")
        playing = chore
        miniGames.play(chore,
                       onDone: { coin in
                           Haptics.success()
                           Sound.play("jg_win")
                           let before = store.wallet.coins
                           store.completeChore(chore)
                           playing = nil
                           flyCoins(from: coin, earned: store.wallet.coins - before, startingAt: before)
                       },
                       onClose: { Sound.play("ui_sheet_down"); playing = nil })
    }

    /// Chore coins: they pop out of the done card and fly into the pill one by one, and the pill counts up as each
    /// lands (Shannon, 15 Nov: finishing a chore should feel satisfying, not just "OK").
    private func flyCoins(from point: CGPoint?, earned: Int, startingAt before: Int) {
        guard earned > 0 else { return }
        let count = min(max(earned / 2, 5), 10)
        let from = point ?? CGPoint(x: coinPillFrame.midX - 120, y: 420)
        let flight = CoinFlight(from: from, count: count, start: Date())
        coinsShown = before
        coinFlight = flight
        for i in 0..<count {
            DispatchQueue.main.asyncAfter(deadline: .now() + FlyingCoins.landing(i)) {
                guard coinFlight?.id == flight.id else { return }
                coinsShown = before + earned * (i + 1) / count
                coinLanded += 1
                Haptics.selection()
                Sound.play("deco_tick")                 // a soft tick as each coin lands
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + FlyingCoins.end(count: count) + 0.45) {
            guard coinFlight?.id == flight.id else { return }
            coinFlight = nil
            coinsShown = nil
        }
    }

    /// Buying: coins leave the pill one by one and drop into what was bought (`point`, global screen points), and the
    /// pill counts down as each one leaves (Shannon, 16 Nov: buying should show your coins going down).
    private func spendCoins(to point: CGPoint, spent: Int, startingAt before: Int) {
        guard spent > 0 else { return }
        let count = min(max(spent / 40, 5), 10)
        let flight = CoinFlight(from: .zero, spendTo: point, count: count, start: Date())
        coinsShown = before
        coinFlight = flight
        for i in 0..<count {
            DispatchQueue.main.asyncAfter(deadline: .now() + SpendingCoins.leaving(i) + 0.04) {
                guard coinFlight?.id == flight.id else { return }
                coinsShown = before - spent * (i + 1) / count
                coinLanded += 1                     // the pill gives a little bump as each coin leaves
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + SpendingCoins.end(count: count) + 0.2) {
            guard coinFlight?.id == flight.id else { return }
            coinFlight = nil
            coinsShown = nil
        }
    }

    // MARK: - Trying something from the Shop in a room you can't decorate

    /// In a room you can't decorate (a friend's deck), trying a Shop piece or space means going to your own deck
    /// (or the tree): ask first. It used to move you there straight away (Shannon, 17 Nov).
    private func askOrTry(_ pick: LeaveToTry) {
        if let here = store.currentRoom, !store.canEdit(here) {
            Haptics.light()
            Sound.play("ui_pop")
            withAnimation(.easeOut(duration: 0.2)) { leaveToTry = pick }
        } else {
            go(pick)
        }
    }

    private func go(_ pick: LeaveToTry) {
        switch pick {
        case .piece(let id):
            if let def = ItemCatalog.item(id) { tryOn(def) }
        case .space(let id):
            if let kind = Treehouse.kinds.first(where: { $0.id == id }) { trySpace(kind) }
        }
    }

    /// "Try it in your deck?" with Go to my deck / Stay here, in the guide card's style.
    private func leaveCard(_ pick: LeaveToTry) -> some View {
        // Just the headline and the two buttons (Shannon, 17 Nov: "this needs to be more concise").
        let here: String = {
            guard let room = store.currentRoom else { return "here" }
            let name = store.displayName(of: room)
            return room.kind == .shared ? name.lowercased() : name
        }()
        return VStack(alignment: .center, spacing: 0) {
            Text("You can't decorate \(here)")
                .font(OB.title(17))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button {
                    Sound.play("ui_back")
                    withAnimation(.easeOut(duration: 0.2)) { leaveToTry = nil }
                } label: {
                    Text("Stay here")
                        .font(OB.title(14))
                        .foregroundStyle(ink)
                        .padding(.horizontal, 16).frame(height: 40)
                        .background(RoundedRectangle(cornerRadius: 14).fill(TH.card))
                        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(TH.honey, lineWidth: 2))
                }
                .buttonStyle(PressStyleButton())
                Button {
                    Haptics.light()
                    leaveToTry = nil
                    go(pick)
                } label: {
                    Text("Go to my deck")
                        .font(OB.title(14))
                        .foregroundStyle(TH.butter)
                        .padding(.horizontal, 16).frame(height: 40)
                        .background(RoundedRectangle(cornerRadius: 14).fill(accent).shadow(color: TH.shadow, radius: 6, y: 3))
                }
                .buttonStyle(PressStyleButton())
            }
            .padding(.top, 14)
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 18).padding(.top, 16).padding(.bottom, 16)
        .fixedSize()
        .background(RoundedRectangle(cornerRadius: 20).fill(TH.card).shadow(color: TH.shadow, radius: 6, y: 3))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(TH.honey, lineWidth: 2))
    }

    // MARK: - Trying a space on the tree

    /// Tapped a space in the Shop (Shannon, 15 Nov): back to the tree, where it stands on your deck in place of what's
    /// there, with ✕ and ✓ above it, like furniture in a room.
    private func trySpace(_ kind: Treehouse.Kind) {
        guard myRoom != nil else { return }
        showStore = false
        decorating = false
        selectedID = nil
        selectionAnchor = nil
        if store.currentRoomID != nil { store.enterRoom(nil) }
        spaceTrial = kind
    }

    /// ✕: put your deck back as it was and open the Shop again where you were.
    private func cancelSpaceTrial() {
        Sound.play("ui_sheet_up")
        spaceTrial = nil
        showStore = true
    }

    /// ✓: buy it if it isn't yours yet, and switch your room to it. It sparkles.
    private func confirmSpaceTrial() {
        guard let kind = spaceTrial, let room = myRoom else { return }
        if !store.owns(kind) {
            let before = store.wallet.coins
            guard store.buy(kind) else {                      // not enough coins: it says so, and the trial stays
                Haptics.warning()
                Sound.play("ui_warn")
                return
            }
            Haptics.success()
            Sound.play("jg_buy")
            if let spot = spaceTrialSpot {
                spendCoins(to: CGPoint(x: spot.midX, y: spot.midY), spent: before - store.wallet.coins, startingAt: before)
            }
        } else {
            Haptics.success()
            Sound.play("deco_space")
        }
        if room.space != kind.id { store.setSpace(kind, for: room) }
        spaceTrial = nil
        let start = Date()
        spaceSparkle = start
        DispatchQueue.main.asyncAfter(deadline: .now() + SparkleBurst.duration + 0.1) {
            if spaceSparkle == start { spaceSparkle = nil }
        }
    }

    /// The green check: done with this piece (buying it first if it's being tried on), and done decorating.
    private func finishDecorating() {
        tryingFromShop = false
        selectedID = nil
        selectionAnchor = nil
        if store.tryOn != nil { store.cancelTryOn() }
        decorating = false
    }

    /// Tapped furniture in the Store: try it in the room you're in (or your own room, if you can't decorate this
    /// one). Nothing is bought until the green check.
    private func tryOn(_ def: ItemDefinition) {
        showStore = false
        let room: Room? = {
            if let here = store.currentRoom, store.canEdit(here) { return here }
            return myRoom
        }()
        guard let room else { return }
        if store.currentRoomID != room.id { store.enterRoom(room.id) }
        let spot = tryOnSpot
        tryOnSpot = nil
        if store.startTryOn(def, in: room, spot: spot) {
            decorating = true
            selectedID = HouseStore.tryOnID
            tryingFromShop = true
        }
    }

    // MARK: - The gift nook (Shannon, 17 Nov)

    private func isMine(_ room: Room) -> Bool { room.kind == .bedroom && room.ownerID == store.uid }

    /// On the nook in the room: your own shows how many gifts wait (a red count); a friend's says whose it is.
    /// Also a "Gift nook" button for VoiceOver (and UI tests): the nook itself is drawn by SpriteKit.
    @ViewBuilder
    private func nookMarks(_ room: Room, in size: CGSize) -> some View {
        if let f = nookFrame, !decorating, f.width > 1 {
            let waiting = store.giftsWaiting.count + newDrawingsWaiting
            if isMine(room) {
                if waiting > 0 {
                    NookCountBadge(count: waiting)
                        .position(x: f.maxX + 6 - 12, y: f.minY - 4 + 12)
                        .opacity(nookZoom == nil ? 1 : 0)
                        .animation(.easeOut(duration: 0.16), value: nookZoom == nil)
                }
            } else if nookZoom == nil {
                if let c = store.carrying, c.to == room.ownerID {
                    NookCarryHighlight(frame: f, text: "Tap to put your \(c.item.lowerName) in")
                } else if scrap.carry?.to == room.ownerID {
                    NookCarryHighlight(frame: f, text: "Tap to put your drawing in")
                } else {
                    NookTapBubble(text: "\(store.house?.name(of: room.ownerID) ?? "Friend")'s gift nook")
                        .position(x: f.midX, y: f.minY - 22)
                        .accessibilityHidden(true)
                }
            }
            Color.clear
                .frame(width: f.width, height: f.height)
                .position(x: f.midX, y: f.midY)
                .allowsHitTesting(false)
                .accessibilityElement()
                .accessibilityLabel(isMine(room) ? (waiting > 0 ? "Gift nook, \(waiting) waiting" : "Gift nook")
                                                 : "\(store.house?.name(of: room.ownerID) ?? "Friend")'s gift nook")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { tappedNook() }
        }
        if let c = store.carrying, nookZoom == nil, !decorating {
            NookCarryChip(item: c.item, name: store.giftFriendName(c.to)) { goToFriendRoom(c.to) }
                .position(x: 16 + 95, y: size.height - 74)
        }
    }

    /// Give in the café (CafeView.onDeliver): you leave the café and you're in the friend's room with what you made;
    /// their nook glows until you tap it. False: they have no room, so the café puts it in by itself.
    private func takeToFriend(_ item: CafeGiftItem, to friend: String) -> Bool {
        guard let room = store.rooms.first(where: { $0.kind == .bedroom && $0.ownerID == friend }) else { return false }
        // The loading screen fades in over the café right away (the café draws it too). Once it covers everything the
        // café goes with no animation (the same loading screen is underneath, so nothing moves), and only then is
        // their room built, out of sight, so its work can't stutter a visible transition.
        TravelModel.shared.travel = TreeLoading(title: "Off to \(store.giftFriendName(friend))'s deck", subtitle: "with your \(item.lowerName)",
                                   item: item, start: Date())
        let target = room.id
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64((TreeLoading.appear + 0.2) * 1_000_000_000))   // fully covered first
            Sound.play("sfx_door_close")
            // the café goes at once, not sliding down (the same loading screen is under it, so nothing seems to move)
            UIView.setAnimationsEnabled(false)
            var quiet = Transaction()
            quiet.disablesAnimations = true
            withTransaction(quiet) { store.inCafe = false }
            try? await Task.sleep(nanoseconds: 120_000_000)
            UIView.setAnimationsEnabled(true)
            selectedID = nil
            decorating = false
            nookFrame = nil                           // so we know when their room has drawn its nook
            store.carrying = CarriedGift(item: item, to: friend)
            store.enterRoom(target)
            let t0 = Date()
            for _ in 0..<80 {                         // at most ~8 s
                let ready = store.currentRoomID == target && nookFrame != nil && !store.inCafe
                if ready && Date().timeIntervalSince(t0) >= TreeLoading.minimum { break }
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
            let travel = TravelModel.shared
            guard var l = travel.travel else { return }
            l.readyAt = Date()
            travel.travel = l
            try? await Task.sleep(nanoseconds: UInt64((TreeLoading.fill + TreeLoading.hold) * 1_000_000_000))
            l.leavingAt = Date()
            travel.travel = l
            try? await Task.sleep(nanoseconds: UInt64(TreeLoading.fade * 1_000_000_000))
            travel.travel = nil
        }
        return true
    }

    private func goToFriendRoom(_ friend: String) {
        guard let room = store.rooms.first(where: { $0.kind == .bedroom && $0.ownerID == friend }) else { return }
        Sound.play("ui_pop")
        if store.currentRoomID != room.id { store.enterRoom(room.id) }
    }

    /// Their nook up close: the room moves in on it as for your own, the doors open, and you drag the gift in.
    private func openDrop() {
        guard nookZoom == nil, let f = nookFrame,
              let zoom = NookZoom(room: f.offsetBy(dx: roomOrigin.x, dy: roomOrigin.y), screen: UIScreen.main.bounds.size)
        else { return }
        Haptics.light()
        Sound.play("sfx_door_open")
        selectedID = nil
        nookDrop = NookDropState(start: Date().addingTimeInterval(0.55))
        nookT = 0
        nookZoom = zoom
        DispatchQueue.main.async {
            withAnimation(.timingCurve(0.45, 0, 0.25, 1, duration: 0.85)) { nookT = 1 }
        }
    }

    /// It's in: sent now; the doors close, the view zooms back out to their room, and it shows through their glass.
    private func landedInNook() {
        guard let c = store.carrying, var drop = nookDrop, drop.landed == nil else { return }
        Sound.play("deco_place")
        Haptics.success()
        drop.landed = Date()
        nookDrop = drop
        store.sendGift(c.item, to: c.to)
        let name = store.giftFriendName(c.to)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) { Sound.play("sfx_door_close") }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.25) {
            guard var zoom = nookZoom, nookDrop != nil else { return }
            zoom.closing = true
            nookZoom = zoom
            withAnimation(.timingCurve(0.45, 0, 0.25, 1, duration: 0.72)) { nookT = 0 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) {
                nookZoom = nil
                nookDrop = nil
                store.carrying = nil
                showToast("Your \(c.item.lowerName) is waiting in \(name)'s gift nook\u{00A0}♡")
            }
        }
    }

    /// Tapped the nook (not decorating): yours opens up close; a friend's says what it's for.
    private func tappedNook() {
        guard let room = store.currentRoom, !decorating, !showStore, nookZoom == nil else { return }
        if let c = store.carrying, c.to == room.ownerID {
            openDrop()
            return
        }
        // Drawings share the glass-door nook (Shannon, 19 Nov: one gift nook): bringing one, or new ones waiting for
        // you, open the scrapbook's nook screen; otherwise the café gifts' close-up.
        if scrap.carry?.to == room.ownerID || (isMine(room) && newDrawingsWaiting > 0) {
            Haptics.light()
            openScrapbook(.nook(owner: room.ownerID))
            return
        }
        if isMine(room) {
            openNook()
            return
        }
        Haptics.light()
        Sound.play("ui_pop")
        let name = store.house?.name(of: room.ownerID) ?? "Your friend"
        if let mine = store.myGiftsWaiting(for: room.ownerID).last {
            showToast("Your \(mine.item.lowerName) is waiting in \(name)'s gift nook\u{00A0}♡")
        } else {
            showToast("\(name)'s gift nook. Make something at the café and give it to \(name): it waits here for them\u{00A0}♡")
        }
    }

    /// The room moves in on its nook until it lies on the close-up's; then the glass doors swing open (850 ms).
    private func openNook() {
        guard nookZoom == nil, let f = nookFrame,
              let zoom = NookZoom(room: f.offsetBy(dx: roomOrigin.x, dy: roomOrigin.y), screen: UIScreen.main.bounds.size)
        else { return }
        Haptics.light()
        Sound.play("sfx_door_open")
        selectedID = nil
        nookModel.arrive(store)
        nookT = 0
        nookZoom = zoom
        DispatchQueue.main.async {
            withAnimation(.timingCurve(0.45, 0, 0.25, 1, duration: 0.85)) { nookT = 1 }
        }
    }

    /// The back arrow: the close-up shrinks back onto the nook in the room (720 ms).
    #if DEBUG
    /// Debug builds: launch with -giftNookDemo to go to your room, open your gift nook and close it again on its own
    /// (to record the close-up in the simulator; add -giftNookFakeGifts for four gifts to look at).
    private func nookDemo() async {
        guard ProcessInfo.processInfo.arguments.contains("-giftNookDemo") else { return }
        for _ in 0..<60 {
            if let mine = store.rooms.first(where: isMine) { store.enterRoom(mine.id); break }
            try? await Task.sleep(nanoseconds: 500_000_000)
        }
        for _ in 0..<40 where nookFrame == nil { try? await Task.sleep(nanoseconds: 250_000_000) }
        try? await Task.sleep(nanoseconds: 3_000_000_000)
        openNook()
        try? await Task.sleep(nanoseconds: 2_500_000_000)
        if let first = store.giftsWaiting.first {               // open the first gift from its shelf, then put it back
            nookModel.open(first, slot: NookLayout.slots[0])
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            nookModel.putBack()
            try? await Task.sleep(nanoseconds: 1_200_000_000)
        }
        closeNook()
    }
    #endif

    /// First the glass doors close (Shannon, 18 Nov), then the view zooms back out.
    private func closeNook() {
        guard var zoom = nookZoom, !zoom.closing else { return }
        Sound.play("sfx_door_close")
        zoom.closing = true
        nookZoom = zoom
        nookModel.closeDoors()
        let doors = NookDoors.closeLength
        DispatchQueue.main.asyncAfter(deadline: .now() + doors) {
            guard nookZoom?.closing == true else { return }
            withAnimation(.timingCurve(0.45, 0, 0.25, 1, duration: 0.72)) { nookT = 0 }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + doors + 0.75) {
            if nookZoom?.closing == true { nookZoom = nil }
        }
    }

    // MARK: - Shop drawer

    /// How much of the drawer stays up when it's pulled down: the handle and the "Shop" bar.
    private static let shopPeek: CGFloat = 62

    /// How far down the drawer sits: 0 = all the way up; pulled down, only `shopPeek` shows.
    private var shopOffset: CGFloat {
        let base = shopCollapsed ? max(shopHeight - Self.shopPeek, 0) : 0
        return min(max(base + shopDrag, 0), shopHeight + 40)
    }

    /// The room moves up by about as much of the drawer as is showing, so its floor stays above the drawer (the bottom
    /// ~70 pt of a room picture is railings and steps, which can go under it).
    private var roomLift: CGFloat {
        guard showStore, store.currentRoom != nil else { return 0 }
        return max(shopHeight - shopOffset - 70, 0)
    }

    /// Up and down on the drawer pulls it; sideways drags are left to its rows of aisles and pieces.
    private var shopDragGesture: some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { v in
                guard abs(v.translation.height) > abs(v.translation.width) else { return }
                shopDrag = v.translation.height
            }
            .onEnded { v in
                guard shopDrag != 0 else { return }
                let landing = (shopCollapsed ? max(shopHeight - Self.shopPeek, 0) : 0) + v.predictedEndTranslation.height
                if shopCollapsed && v.predictedEndTranslation.height > 90 {
                    closeShop()                                   // pulled down again from the peek: put it away
                } else {
                    setShopCollapsed(landing > (shopHeight - Self.shopPeek) / 2)
                }
            }
    }

    private func setShopCollapsed(_ collapsed: Bool) {
        if collapsed != shopCollapsed { Haptics.selection() }
        withAnimation(.spring(response: 0.36, dampingFraction: 0.86)) {
            shopCollapsed = collapsed
            shopDrag = 0
        }
    }

    /// ✕ or a tap on the room: the drawer slides back down.
    private func closeShop(sound: Bool = true) {      // (the drawer's own ✕ plays the sound itself)
        if sound { Sound.play("ui_sheet_down") }
        withAnimation(.spring(response: 0.36, dampingFraction: 0.9)) {
            showStore = false
            shopDrag = 0
        }
    }

    // MARK: - Top bar

    /// The tree's tune at home, each room's own tune inside. The Shop keeps whatever is playing (Shannon, 16 Nov);
    /// its own tune (`Sound.Track.store`) is saved for the café or the kitchen later.
    private var musicTrack: Sound.Track {
        if store.inCafe { return .cafe }              // the café has the café's tune
        guard let room = store.currentRoom else { return .tree }
        return Sound.track(for: room)
    }

    /// Back / people button, the name sign, and your coins (or Done while decorating).
    private var hud: some View {
        VStack(spacing: 6) {
            // The name sign sits exactly in the middle of the screen, whatever is on either side of it.
            ZStack(alignment: .top) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 10) {
                        if store.currentRoom != nil {
                            roundButton("chevron.left", label: "Back to the tree") {
                                Sound.play("sfx_door_close")
                                decorating = false
                                store.enterRoom(nil)
                            }
                            .spotlightTarget("back")
                        } else {
                            // House code, players, permissions, nickname.
                            roundButton("person.2.fill", label: "House settings") { showSettings = true }
                        }
                        // Your level (tap: the task board).
                        if !decorating, !GameConfig.cleanUI { levelButton }
                    }
                    Spacer(minLength: 4)
                    VStack(alignment: .trailing, spacing: 10) {
                        CoinPill(coins: coinsShown ?? store.wallet.coins, scale: 1.15)
                            .keyframeAnimator(initialValue: CGFloat(1), trigger: coinLanded) { pill, s in
                                pill.scaleEffect(s, anchor: .leading)
                            } keyframes: { _ in
                                KeyframeTrack {
                                    CubicKeyframe(1.13, duration: 0.06)
                                    SpringKeyframe(1, duration: 0.22, spring: .bouncy)
                                }
                            }
                            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { coinPillFrame = $0 }
                        if !decorating { activitiesButton }
                        // The task board is the notice board painted on the big deck's trunk (RoomScene.onTaskBoard).
                        // Only an older tree's plaza, which has no board in its picture, gets a button instead.
                        if !decorating, !GameConfig.cleanUI, let room = store.currentRoom, room.id == store.bigDeckRoomID,
                           Treehouse.taskBoardArea(for: room) == nil { boardButton }
                    }
                }
                VStack(spacing: 8) {
                    nameSign
                        .padding(.horizontal, 122)      // clear of the coins on the right, the same on the left
                    statusText                          // a brief message right under the title
                        .frame(maxWidth: 250)
                }
            }
            Spacer()
            // Shop above Decorate at the bottom right, on the tree and in every room (Shannon, 15 Nov: layout B).
            // (They step aside while a space is tried on the tree, and while it sparkles after buying.)
            if !decorating, !showStore, spaceTrial == nil, spaceSparkle == nil {
                HStack {
                    Spacer()
                    VStack(alignment: .trailing, spacing: 10) {
                        shopButton
                            .spotlightTarget("storeTab")
                        decorateButton(store.currentRoom)
                            .spotlightTarget("decorate")
                    }
                }
                .opacity(GameConfig.cleanUI ? 0 : 1)
                .allowsHitTesting(!GameConfig.cleanUI)
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 4)
        .padding(.bottom, decorating ? 0 : 6)
    }

    @ViewBuilder
    private var nameSign: some View {
        if let room = store.currentRoom {
            VStack(spacing: 4) {
                Text(store.displayName(of: room))
                    .font(OB.title(18)).lineLimit(1)
                    .minimumScaleFactor(0.6)            // "Your peach pod" fits on a 375-pt phone
                if let line = store.statusLine(for: room) {
                    Text(line).font(OB.text(11))
                        .foregroundStyle(TH.soft).lineLimit(1)
                }
            }
            .foregroundStyle(ink)
            .padding(.horizontal, 13).padding(.vertical, 7)
            .background(sign)
        } else if GameConfig.multipleTrees {
            // Tap the tree's name to see all your houses, switch, or join/create another.
            Button { showHouses = true } label: {
                treeSign(store.myHouses.count > 1 ? "\(store.myHouses.count) TREES · TAP TO SWITCH" : "OUR TREE · \(store.house?.id ?? "")")
            }
            .buttonStyle(.plain)
        } else {
            // One tree per player for the first launch: the name is just a sign.
            treeSign("OUR TREE · \(store.house?.id ?? "")")
                .accessibilityElement(children: .combine)
        }
    }

    /// The tree's name on its wooden sign, with a small line under it.
    private func treeSign(_ line: String) -> some View {
        let name = store.house?.name ?? "Maple Tree"
        let font = { (size: CGFloat) in OB.title(size) }
        return VStack(spacing: 2) {
            // The sign is only ~95 pt wide (clear of the coins), and a name can be 18 letters: big on one line if it
            // fits, a bit smaller if not, and on two lines for the longest (it was cut off with "…" before).
            ViewThatFits(in: .horizontal) {
                Text(name).font(font(22)).lineLimit(1)
                Text(name).font(font(18)).lineLimit(1)
                Text(name).font(font(16)).lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.7)
            }
            Text(line)
                .font(OB.text(10))
                .foregroundStyle(TH.soft)
                .lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(sign)
    }

    private func roundButton(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(ink)
                .frame(width: 42, height: 42)
                .background(Circle().fill(TH.panel).shadow(color: TH.shadow, radius: 6, y: 3))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    /// Decorate: ChatGPT's coral pill with the paintbrush. Where you can't decorate (a friend's room, a shared room you
    /// were switched off for) it stays, greyed with a padlock, and tapping it says why. On the tree it opens a tray of
    /// your spaces only, to switch what stands on your deck (Shannon, 17 Nov).
    private func decorateButton(_ room: Room?) -> some View {
        let allowed = room.map { store.canEdit($0) } ?? (myRoom != nil)
        return Button {
            if allowed {
                Haptics.light()
                Sound.play("deco_on")
                showStore = false
                decorating = true
            } else if let room {
                Haptics.warning()
                Sound.play("ui_warn")
                store.status = store.noPermissionMessage(for: room)
            } else {
                Haptics.warning()
                Sound.play("ui_warn")
                store.status = "Oops, you can't decorate the tree itself. Go into a room first!"
            }
        } label: {
            actionPill("Decorate", icon: allowed ? "paintbrush.pointed.fill" : "lock.fill",
                       style: allowed ? .main : .locked)
        }
        .buttonStyle(PressStyleButton())
        .accessibilityLabel(allowed ? "Decorate" : "Decorate, locked")
    }

    /// The Shop: ChatGPT's cream pill with the shop cart.
    private var shopButton: some View {
        Button { tap(.store) } label: { actionPill("Shop", icon: "bag.fill", style: .plain) }
            .buttonStyle(PressStyleButton())
            .accessibilityLabel("Shop")
    }

    private enum PillStyle { case plain, main, locked }

    /// Shop and Decorate at the bottom right, the same width, one line each (Rumik, 18 Nov: drawn icons, the standard
    /// title font). Shop: a cream pill with a honey edge. Decorate (option A1, "brick"): brown pushed toward red, with a
    /// coral disc behind the brush and a cream ring, so it's seen at once on the wood without looking like a warning.
    /// Where you can't decorate: a pale pill with a padlock, and tapping it says why.
    private static let decorateBrick = Color(hex: "#9C4733")     // ui-ok: Decorate's brick (option A1)
    private static let decorateCoral = Color(hex: "#F08E6E")     // ui-ok: the disc behind the brush

    private func actionPill(_ title: String, icon: String, style: PillStyle) -> some View {
        let fill: Color = style == .main ? Self.decorateBrick : (style == .locked ? TH.off : TH.card)
        let ink: Color = style == .main ? TH.card : (style == .locked ? TH.soft : TH.brown)
        let disc: Color = style == .main ? Self.decorateCoral : (style == .locked ? TH.card.opacity(0.6) : TH.panel)
        return HStack(spacing: 9) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(style == .main ? TH.card : ink)
                .frame(width: 34, height: 34)
                .background(Circle().fill(disc))
            Text(title)
                .font(OB.title(19))
                .lineLimit(1)
                .fixedSize()                       // never on two lines
                .frame(maxWidth: .infinity)        // centred in the space beside the icon
        }
        .foregroundStyle(ink)
        .padding(.leading, 7).padding(.trailing, 12)
        .frame(width: 156, height: 48)
        .background(Capsule().fill(fill).shadow(color: style == .main ? Self.decorateBrick.opacity(0.45) : TH.shadow,
                                                radius: 8, y: 4))
        .overlay(Capsule().strokeBorder(style == .main ? TH.card : TH.honey, lineWidth: style == .main ? 2.5 : 2))
    }

    /// The stars sign's paper changes when this does.
    private var starsSignKey: String {
        let week = Progression.weekKey()
        let parts = StarCategory.all.prefix(3).map { c -> String in
            let star = store.stars(c, week: week)
            return c.id + ":" + star.players.joined(separator: ",") + ":\(star.count)"
        }
        let names = store.house.map { h in h.members.map { h.name(of: $0) }.joined() } ?? ""
        return parts.joined(separator: "|") + names
    }

    /// This week's stars, drawn for the sign on the big deck (avatar and name of each star).
    private func starsSignImage() -> UIImage? {
        let renderer = ImageRenderer(content: StarsSignPaper(rows: starsSignRows))
        renderer.scale = 3
        return renderer.uiImage
    }

    private var starsSignRows: [StarsSignPaper.Row] {
        let week = Progression.weekKey()
        return StarCategory.all.prefix(3).map { c in
            let star = store.stars(c, week: week)
            let who = star.players.first
            return StarsSignPaper.Row(title: c.title, count: star.count, unit: c.unit,
                                      name: who.map { $0 == store.uid ? "You" : (store.house?.name(of: $0) ?? "") },
                                      look: who.map { store.displayLook(of: $0) })
        }
    }

    private func sceneView(_ room: Room) -> some View {
        let snapshot = RoomSnapshot(
            room: room,
            items: store.items(in: room.id),
            // You walk around too, labeled "me"; other players in this room show with their names.
            // Whoever is decorating stands still with the thinking expression.
            visitors: [.init(id: store.uid, name: "me", lookIndex: store.lookIndex(of: store.uid),
                             avatar: store.displayLook(of: store.uid), thinking: decorating && store.canEdit(room))]
                + store.visitors(in: room.id).map {
                    .init(id: $0.id, name: $0.name, lookIndex: store.lookIndex(of: $0.id),
                          avatar: store.displayLook(of: $0.id), thinking: store.isDecorating($0.id))
                },
            editable: store.canEdit(room) && decorating,
            selectedID: selectedID,
            nookGifts: isMine(room) ? store.giftsWaiting.prefix(NookLayout.slots.count).map(\.item)
                : room.kind == .bedroom ? store.nookGifts(of: room.ownerID).prefix(NookLayout.slots.count).map(\.item) : [],
            // The chores waiting here, as little animated props (not while decorating, shopping or playing).
            chores: decorating || showStore || playing != nil || store.tryOn != nil ? []
                : store.readyChores(in: room.id).map { .init(id: $0.id, game: $0.game.id) },
            pointedChore: pointedChore,
            extras: scrap.extras(for: room))
        return GeometryReader { geo in
            SpriteView(scene: holder.scene)
                .onChange(of: snapshot, initial: true) { _, new in holder.scene.apply(new) }
                .onGeometryChange(for: CGPoint.self) { $0.frame(in: .global).origin } action: { roomOrigin = $0 }
            nookMarks(room, in: geo.size)
            // The red X and green check right above the selected piece.
            if decorating, let anchor = selectionAnchor,
               let item = store.items(in: room.id).first(where: { $0.id == selectedID }) {
                let half = Self.bubbleHalfWidth(flip: Treehouse.isTerraces(room))
                selectionBubble(item, flip: Treehouse.isTerraces(room))
                    .fixedSize()
                    .position(x: min(max(anchor.x, half + 8), geo.size.width - half - 8),
                              y: max(anchor.y - 32, 150))
            }
        }
    }

    /// ✕ and ✓ are the same size, so the pair is centred over the piece (Shannon, 15 Nov).
    private static let bubbleButton: CGFloat = 50
    /// The small flip button between them, on the terraces only (Shannon, 16 Nov: sets can't turn, so they flip;
    /// a button is clearer than tapping the set again).
    private static let flipButton: CGFloat = 36
    private static func bubbleHalfWidth(flip: Bool) -> CGFloat {
        flip ? bubbleButton + 10 + flipButton / 2 : bubbleButton + 5
    }

    /// Red X: take the piece out (a piece being tried on just disappears; anything else goes back to your storage).
    /// Green check: done (a piece being tried on is bought first; its price was on its Shop card).
    private func selectionBubble(_ item: PlacedItem, flip: Bool) -> some View {
        let trying = item.id == HouseStore.tryOnID
        let price = item.definition.price
        return HStack(spacing: 10) {
            Button {
                if !ItemCatalog.staysInRoom(item.type) {
                    Haptics.light()
                    Sound.play("deco_putaway")
                }
                if trying {
                    store.cancelTryOn()
                    selectedID = nil
                    selectionAnchor = nil
                    decorating = false
                    if tryingFromShop {             // back to the Shop, right where they were
                        tryingFromShop = false
                        showStore = true
                    }
                } else if ItemCatalog.staysInRoom(item.type) {
                    Haptics.warning()
                    Sound.play("ui_warn")
                    store.status = "The gift nook stays in your room"
                } else {
                    store.putAway(item)
                    selectedID = nil
                    selectionAnchor = nil
                }
            } label: {
                artButton("ui_cancel", size: Self.bubbleButton, fallback: "xmark", color: "#D9503A")
                    .opacity(ItemCatalog.staysInRoom(item.type) ? 0.45 : 1)
            }
            .buttonStyle(PressStyleButton())
            .accessibilityLabel(trying ? "Don't buy it" : "Put it away")

            if flip {
                Button {
                    Haptics.selection()
                    Sound.play("deco_tick")
                    if trying { store.flipTryOn() } else { store.flipItem(item) }
                } label: {
                    artButton("ui_flip", size: Self.flipButton, fallback: "arrow.left.and.right", color: "#C98A1A")
                }
                .buttonStyle(PressStyleButton())
                .accessibilityLabel("Flip it")
            }

            Button {
                if trying {
                    if let t = store.tryOn { holder.scene.celebrate(type: t.definition.id, col: t.col, row: t.row) }
                    let before = store.wallet.coins
                    let piece = selectionAnchor.map { CGPoint(x: $0.x + roomOrigin.x, y: $0.y + roomOrigin.y + 40) }
                    if store.buyTryOn() {
                        Haptics.success()
                        Sound.play("jg_buy")
                        if let piece { spendCoins(to: piece, spent: before - store.wallet.coins, startingAt: before) }
                        finishDecorating()
                    } else {
                        Haptics.warning()
                        Sound.play("ui_warn")
                        holder.scene.cancelCelebration()
                    }
                } else {
                    Sound.play("deco_off")
                    finishDecorating()
                }
            } label: {
                artButton("ui_ok", size: Self.bubbleButton, fallback: "checkmark", color: "#5E9E48")
            }
            .buttonStyle(PressStyleButton())
            .accessibilityLabel(trying ? "Buy it for \(price) coins" : "Done")
        }
        .shadow(color: TH.shadow, radius: 6, y: 3)
    }

    /// ChatGPT's hand-drawn ✕ and ✓ (15 Nov; Shannon picked the cream pair), or a plain circle if the picture is missing.
    @ViewBuilder
    private func artButton(_ name: String, size: CGFloat, fallback: String, color: String) -> some View {
        if let image = NodeFactory.image(named: name) {
            Image(uiImage: image).resizable().scaledToFit().frame(width: size, height: size)
        } else {
            Image(systemName: fallback)
                .font(.system(size: size * 0.38, weight: .black))
                .foregroundStyle(.white)
                .frame(width: size, height: size)
                .background(Circle().fill(Color(hex: color)))
                .overlay(Circle().strokeBorder(TH.honey, lineWidth: 2))
        }
    }

    /// The wooden name sign used for the tree's and the rooms' titles.
    private var sign: some View {
        // A cream card with a thin honey edge, turned a little like the onboarding's cards.
        RoundedRectangle(cornerRadius: 18)
            .fill(TH.card)
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(TH.honey, lineWidth: 2))
            .shadow(color: TH.shadow, radius: 8, y: 4)
            .rotationEffect(.degrees(-2))
    }

    /// The game's messages ("Bought the bed!", "Only Ari can decorate this room"...), shown only for a few seconds after
    /// something happens (Shannon, 15 Nov: no sign sitting on screen; "You are the owner" used to stay up for good).
    @ViewBuilder
    private var statusText: some View {
        if let message = toast {
            Text(message)
                .font(OB.text(13))
                .foregroundStyle(ink)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 16).fill(cream).shadow(color: TH.shadow, radius: 6, y: 3))
                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(TH.honey, lineWidth: 2))
                .transition(.move(edge: .top).combined(with: .opacity))
                .allowsHitTesting(false)
        }
    }

    /// Messages that only describe how things are (not something that just happened) aren't shown.
    private static func worthShowing(_ message: String) -> Bool {
        let quiet = ["You are the owner", "You are a member", "Starting", "Signing in", "Joined ", "House created", "Ready"]
        return !message.isEmpty && !quiet.contains { message.hasPrefix($0) }
    }

    private func showToast(_ message: String) {
        guard Self.worthShowing(message) else { return }
        toast = message
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 3_200_000_000)
            if toast == message { toast = nil }
        }
    }

    // MARK: - Decorate sheet

    /// A short sheet at the bottom, like the demo: only what's in your storage, one row of tiles.
    /// The tab bar steps aside while it's open, so most of the room stays visible.
    /// On the tree (`onTree`, `room` = your own deck) it shows only your spaces; Furniture is there but locked.
    private func decorateSheet(_ room: Room, onTree: Bool = false) -> some View {
        let mine = room.kind == .bedroom && room.ownerID == store.uid
        let tab = onTree ? .space : (mine ? trayTab : .furniture)
        return VStack(spacing: 8) {
            Capsule().fill(TH.honey).frame(width: 40, height: 5)
            HStack(spacing: 6) {
                Text(onTree ? "Your deck" : "Decorate").font(OB.title(16))
                Spacer()
                if onTree {
                    lockedTrayTab(.furniture)
                } else {
                    trayTabButton(.furniture, selected: tab)
                }
                if mine { trayTabButton(.space, selected: tab) }       // your own room only
                if selectedID == nil {
                    Button { Sound.play("deco_off"); finishDecorating() } label: {
                        artButton("ui_ok", size: 38, fallback: "checkmark", color: "#5E9E48")
                    }
                    .buttonStyle(PressStyleButton())
                    .accessibilityLabel("Done decorating")
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    if tab == .space {
                        spaceTiles(room)
                    } else {
                        furnitureTiles(room)
                    }
                }
                .padding(.top, 8).padding(.horizontal, 2)
            }
            .frame(height: 104)
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 22).padding(.top, 12).padding(.bottom, 14)
        .frame(maxWidth: .infinity)
        .background(
            // The light honey panel with cream tiles, as in the character creator.
            UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30)
                .fill(TH.panel)
                .shadow(color: TH.shadow, radius: 12, y: -4)
                .padding(.bottom, -4)
                .ignoresSafeArea(edges: .bottom))
        .spotlightTarget("tray")
    }

    private func trayTabButton(_ tab: TrayTab, selected: TrayTab) -> some View {
        Button { Haptics.selection(); Sound.play("ui_tab"); trayTab = tab } label: {
            Text(tab.rawValue)
                .font(OB.title(13, heavy: false))
                .foregroundStyle(tab == selected ? TH.butter : ink)
                .padding(.horizontal, 16).padding(.vertical, 8)
                .background(Capsule().fill(tab == selected ? ink : TH.card))
                .overlay(Capsule().strokeBorder(tab == selected ? .clear : wood, lineWidth: 2))
        }
        .buttonStyle(.plain)
    }

    /// A tab you can't use here: greyed, with a padlock; tapping it says where it works.
    private func lockedTrayTab(_ tab: TrayTab) -> some View {
        Button {
            Haptics.warning()
            Sound.play("ui_warn")
            store.status = "Furniture goes inside. Tap your deck to go in and decorate it."
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "lock.fill").font(.system(size: 10, weight: .heavy))
                Text(tab.rawValue).font(OB.title(12))
            }
            .foregroundStyle(TH.soft)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(Capsule().fill(TH.off))
            .overlay(Capsule().strokeBorder(TH.honey, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(tab.rawValue), locked on the tree")
    }

    /// What's in your storage, in Store order. Tap a tile to put that piece in the room.
    @ViewBuilder
    private func furnitureTiles(_ room: Room) -> some View {
        let owned = ItemCatalog.all.filter { store.wallet.count($0.id) > 0 && Treehouse.fits($0.id, in: room) }
        if owned.isEmpty {
            VStack(spacing: 4) {
                Text("Your storage is empty").font(OB.title(13))
                Text("Buy furniture in the Shop, or tap a piece in the room and tap the red X to put it away.")
                    .font(OB.text(11))
                    .foregroundStyle(TH.soft)
                    .multilineTextAlignment(.center)
                Button {
                    decorating = false
                    selectedID = nil
                    showStore = true
                } label: {
                    THButtonLabel(title: "Visit the Shop", size: 13, height: 30)
                }
                .buttonStyle(.plain)
            }
            .containerRelativeFrame(.horizontal)
        } else {
            ForEach(owned) { def in
                trayTile(picture: def.assetName, name: def.name, selected: false,
                         count: store.wallet.count(def.id), price: nil) {
                    if let id = store.addItem(def, to: room) {
                        Haptics.light()
                        Sound.play("deco_place")
                        selectedID = id
                    } else {
                        Haptics.warning()
                        Sound.play("ui_warn")
                    }
                }
            }
        }
    }

    /// Kinds of space: the bare deck you start with, then the ones from the Store (locked until bought).
    @ViewBuilder
    private func spaceTiles(_ room: Room) -> some View {
        // The bare deck from outside, like the other spaces' tiles (the plain deck the tree draws), if it's there.
        let bare = NodeFactory.image(named: Treehouse.starterDeckPicture) != nil ? Treehouse.starterDeckPicture
                                                                                 : Treehouse.bareDeckPicture
        trayTile(picture: bare, name: "Bare deck", selected: room.space.isEmpty,
                 count: 1, price: nil) {
            Haptics.selection()
            Sound.play("deco_space")
            store.setSpace(nil, for: room)
        }
        ForEach(Treehouse.kinds) { kind in
            trayTile(picture: kind.outside, name: kind.name, selected: room.space == kind.id,
                     count: 1, price: store.owns(kind) ? nil : kind.price) {
                if store.owns(kind) {
                    Haptics.success()
                    Sound.play("deco_space")
                    store.setSpace(kind, for: room)
                } else {
                    decorating = false
                    selectedID = nil
                    shopAisle = "Spaces"
                    shopScroll = kind.bagKey
                    showStore = true
                }
            }
        }
    }

    private func trayTile(picture: String, name: String, selected: Bool, count: Int, price: Int?,
                          action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Group {
                    if let image = NodeFactory.image(named: picture) {
                        Image(uiImage: image).resizable().scaledToFit()
                    } else {
                        Color.clear
                    }
                }
                .frame(width: 58, height: 50)
                .opacity(price == nil ? 1 : 0.45)
                if let price {
                    HStack(spacing: 3) {
                        CoinDot(size: 10)
                        Text("\(price)").font(OB.title(11))
                    }
                } else {
                    Text(name).font(OB.text(10.5))
                        .lineLimit(1).minimumScaleFactor(0.75)
                }
            }
            .foregroundStyle(ink)
            .padding(.horizontal, 6).padding(.top, 8).padding(.bottom, 6)
            .frame(width: 80, height: 90)
            .background(RoundedRectangle(cornerRadius: 18).fill(selected ? TH.butter : TH.card))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(selected ? wood : .clear, lineWidth: 3))
            .overlay(alignment: .topTrailing) {
                if count > 1 {
                    Text("×\(count)")
                        .font(OB.title(11))
                        .foregroundStyle(TH.butter)
                        .padding(.horizontal, 6).padding(.vertical, 1)
                        .background(Capsule().fill(ink))
                        .offset(x: 5, y: -7)
                }
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Level, task board

    /// Your level under the back / settings button: tap for the task board.
    private var levelButton: some View {
        let step = Progression.inLevel(store.progress.xp)
        return Button {
            Haptics.selection()
            Sound.play("ui_sheet_up")
            showBoard = true
        } label: {
            LevelBadge(level: store.level, fraction: Double(step.have) / Double(max(step.need, 1)), size: 46)
                .shadow(color: TH.shadow, radius: 4, y: 2)
        }
        .buttonStyle(PressStyleButton())
        .accessibilityLabel("Level \(store.level), \(step.have) of \(step.need) XP. Task board")
    }

    /// The task board as a button: only on an older tree's plaza, whose picture has no board painted on it.
    private var boardButton: some View {
        Button {
            Haptics.selection()
            Sound.play("ui_sheet_up")
            showBoard = true
        } label: {
            Image(systemName: "list.clipboard.fill")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(TH.brown)
                .frame(width: 54, height: 54)
                .background(Circle().fill(TH.card).shadow(color: TH.shadow, radius: 4, y: 2))
                .overlay(Circle().strokeBorder(TH.honey, lineWidth: 2))
                .overlay(alignment: .topTrailing) {
                    if store.rewardsWaiting > 0 {
                        Circle().fill(TH.alert).frame(width: 14, height: 14)
                            .overlay(Circle().strokeBorder(TH.card, lineWidth: 2))
                            .offset(x: 2, y: -2)
                    }
                }
        }
        .buttonStyle(PressStyleButton())
        .accessibilityLabel(store.rewardsWaiting > 0 ? "Task board, rewards to collect" : "Task board")
    }

    /// "See them" on the level-up card: the Shop, at the first piece that just unlocked.
    private func openShop(newAt level: Int) {
        let pieces = Progression.newPieces(at: level)
        let terraces = store.currentRoom.map(Treehouse.isTerraces) ?? false
        let aisle = ItemCatalog.aisles.first { a in
            Treehouse.terracesAisles.contains(a.name) == terraces && a.items.contains { pieces.contains($0) }
        }
        shopAisle = aisle?.name
        shopScroll = aisle?.items.first { pieces.contains($0) }?.id
        decorating = false
        selectedID = nil
        Sound.play("shop_open")
        showStore = true
    }

    // MARK: - Tab bar

    /// Activities: a round button under the coins, with how many chores are waiting. (The rooms no longer show their
    /// chores as bubbles: Shannon, 15 Nov, "the activity notif should be enough".)
    private var activitiesButton: some View {
        let waiting = store.readyChores().count
        return Button { tap(.activities) } label: {
            Group {
                if let image = NodeFactory.image(named: "ui_activities") {     // the clipboard with a leaf (15 Nov)
                    Image(uiImage: image).resizable().scaledToFit()
                } else {
                    Image(systemName: "checklist").font(.system(size: 23, weight: .bold)).foregroundStyle(ink)
                }
            }
                .frame(width: 60, height: 60)
                .shadow(color: TH.shadow, radius: 6, y: 3)
                .overlay(alignment: .topTrailing) {
                    if waiting == 0, store.rewardsWaiting > 0 {
                        // Nothing to play, but something to collect on the task board.
                        Circle().fill(TH.alert)
                            .frame(width: 16, height: 16)
                            .overlay(Circle().strokeBorder(cream, lineWidth: 2))
                            .offset(x: 4, y: -4)
                    }
                    if waiting > 0 {
                        Text("\(waiting)")
                            .font(OB.title(14))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6).frame(minWidth: 25, minHeight: 25)
                            .background(Capsule().fill(TH.alert))
                            .overlay(Capsule().strokeBorder(cream, lineWidth: 2))
                            .offset(x: 7, y: -7)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(waiting > 0 ? "Activities, \(waiting) waiting" : "Activities")
    }

    private func tap(_ tab: Tab) {
        Haptics.selection()
        switch tab {
        case .store:
            Sound.play(showStore ? "ui_sheet_down" : "shop_open")
            showStore.toggle()              // tapping Store again closes it
        case .tree:
            Sound.play(store.currentRoom != nil ? "sfx_door_close" : "ui_tab")
            showStore = false
            decorating = false
            store.enterRoom(nil)
        case .activities:
            Sound.play("ui_sheet_up")
            showStore = false
            decorating = false
            showActivities = true
        }
    }
}

/// Art buttons: a little press-in when tapped.
struct PressStyleButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Plain text buttons in a bubble.
struct BubbleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 12).frame(height: 34)
            .background(RoundedRectangle(cornerRadius: 11).fill(configuration.isPressed ? TH.panel : .clear))
    }
}

/// Tray icon: the piece's picture.
struct ItemSwatch: View {
    let def: ItemDefinition

    var body: some View {
        if let image = NodeFactory.image(named: def.assetName) {
            Image(uiImage: image).resizable().scaledToFit()
        } else {
            RoundedRectangle(cornerRadius: 8).fill(Color.gray.opacity(0.4))
        }
    }
}

/// Keeps one SpriteKit scene alive for the whole house screen.
final class SceneHolder: ObservableObject {
    let scene = RoomScene(size: CGSize(width: 400, height: 700))
}
