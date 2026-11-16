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
    @State private var shopAisle: String? = nil           // where the Shop drawer was (aisle, piece): it reopens there
    @State private var shopScroll: String? = nil
    @State private var tryingFromShop = false             // ✕ on a piece being tried opens the Shop again
    @State private var toast: String?          // the message on screen for a moment (see statusText)
    @State private var playing: Chore?          // the mini-game on screen
    @ObservedObject private var miniGames = MiniGames.shared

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

    private let ink = Color(hex: "#3B3D40")
    private let wood = Color(hex: "#5A3D29")
    private let cream = Color(hex: "#FFFDF7")
    private let accent = Color(hex: "#E9763D")

    var body: some View {
        ZStack(alignment: .bottom) {
            // The tree or the room, edge to edge.
            ZStack {
                if let room = store.currentRoom {
                    sceneView(room)
                        .transition(.scale(scale: 0.92).combined(with: .opacity))
                } else {
                    HouseOverviewView(onEnter: { room in store.enterRoom(room.id) },
                                      onInvite: { showInvite = true })
                        .transition(.opacity)
                }
            }
            .ignoresSafeArea()
            .animation(.easeInOut(duration: 0.25), value: store.currentRoomID)

            // Top bar and floating buttons (they step aside while shopping, like the demo).
            hud
                .allowsHitTesting(!showStore)

            // The first-steps guide for new players when nothing is spotlit: above the tabs on the tree, under the
            // name sign in a room. (With a spotlight, the card comes with the overlay below.)
            if let coach, coach.target == nil {
                coachCard(coach)
                    .padding(.horizontal, 12)
                    .padding(.top, 104)
                    .padding(.bottom, 130)              // clear of Shop and Decorate
                    .frame(maxHeight: .infinity, alignment: store.currentRoom == nil ? .bottom : .top)
                    .transition(.opacity)
            }

            if showStore {
                // The Shop: a short drawer, so the room stays in view. Tapping the room closes it.
                Color.white.opacity(0.001)
                    .ignoresSafeArea()
                    .onTapGesture { showStore = false }
                VStack {
                    Spacer()
                    StoreView(onClose: { showStore = false }, onTryOn: { def in tryOn(def) },
                              aisle: $shopAisle, scrolledTo: $shopScroll)
                        .environmentObject(store)
                }
                .transition(.move(edge: .bottom))
            }

            // The Decorate tray (not while a piece from the Shop is being tried: then it's just the piece, ✕ and ✓).
            if let room = store.currentRoom, decorating, store.canEdit(room), store.tryOn == nil {
                decorateSheet(room)
                    .transition(.move(edge: .bottom))
            }

            // The Activities mini-games, over everything (the page draws its own dim background). Always here so the
            // games page is loaded before the first chore; it only shows and takes touches while a game is on.
            MiniGameLayer()
                .ignoresSafeArea()
                .allowsHitTesting(miniGames.showing)
                .accessibilityHidden(!miniGames.showing)
                .zIndex(10)
        }
        .overlayPreferenceValue(SpotlightKey.self) { anchors in
            if let coach, let target = coach.target {
                GeometryReader { proxy in
                    if let anchor = anchors[target] {
                        SpotlightOverlay(hole: proxy[anchor]) { coachCard(coach) }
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
        .animation(.easeOut(duration: 0.25), value: showStore)
        .animation(.easeOut(duration: 0.25), value: decorating)
        .animation(.easeOut(duration: 0.25), value: store.coachStep)
        .animation(.easeOut(duration: 0.2), value: coach?.target)
        .animation(.easeOut(duration: 0.25), value: playing?.id)
        .background(Color(hex: "#F5EFE3").ignoresSafeArea())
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
        .sheet(isPresented: $showActivities) {
            ActivitiesSheet(onPlay: { chore in
                showActivities = false
                miniGames.prepare()
                // First the sheet slides away (about 0.3 s), then the room, then the game (Shannon, 15 Nov: the room
                // used to jump under the closing sheet). Not onDismiss: it comes ~0.4 s after the sheet has gone.
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 300_000_000)
                    play(chore)
                }
            })
            .environmentObject(store)
        }
        .sheet(item: $comingSoon) { tab in
            ContentUnavailableView(tab.rawValue, systemImage: tab.icon,
                                   description: Text("Coming soon."))
                .presentationDetents([.medium])
        }
        .onAppear {
            holder.scene.onSelect = { id in selectedID = id }
            holder.scene.onMove = { item, origin, surface in
                if item.id == HouseStore.tryOnID {
                    store.moveTryOn(to: origin, on: surface)
                } else {
                    store.moveItem(item, to: origin, on: surface)
                }
            }
            holder.scene.onSelectionAnchor = { point in selectionAnchor = point }
        }
        .onChange(of: decorating) { _, on in
            store.setDecorating(on)
            if !on, store.tryOn != nil { store.cancelTryOn() }      // left Decorate without buying
        }
        .onChange(of: store.status) { _, message in showToast(message) }
        .animation(.easeOut(duration: 0.25), value: toast)
        .onChange(of: store.purchases) { _, _ in
            if store.coachStep == 1 { store.setCoachStep(2) }       // guide step 2: bought something
        }
        .onChange(of: store.currentRoomID) { _, _ in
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
    private static let bigDeckID = GameConfig.livingRoomID

    private var coach: Coach? {
        guard let step = store.coachStep, !showStore, !showInvite, !showSettings, !showHouses, !showActivities,
              playing == nil else { return nil }
        let label = myRoom.map { Treehouse.label(for: $0) } ?? "room"
        switch step {
        case 0:
            let title = "Make it yours"
            guard let room = store.currentRoom else {
                return Coach(step: 0, title: "This is your \(label)!", detail: "Tap it to go inside.",
                             target: myRoom.map { "room-" + $0.id })
            }
            if room.id != myRoom?.id {
                return Coach(step: 0, title: title, detail: "Go back to the tree to find your \(label).", target: "back")
            }
            if !decorating {
                return Coach(step: 0, title: title, detail: "Your deck comes with a few things to start. Tap Decorate to move them around.", target: "decorate")
            }
            if selectedID == nil {
                return Coach(step: 0, title: title, detail: "Tap any piece in your room, like the bed or a cushion.")
            }
            return Coach(step: 0, title: title, detail: "Drag it somewhere new, then tap the green check.")
        case 1:
            if let tryOn = store.tryOn {
                return Coach(step: 1, title: "Like it?",
                             detail: "Drag it around, then tap the green check to buy it for \(tryOn.definition.price) coins, or the red X to put it back.")
            }
            if decorating {
                return Coach(step: 1, title: "Pick something new at the Shop", detail: "Tap the green check to finish decorating first.")
            }
            return Coach(step: 1, title: "Pick something new at the Shop",
                         detail: "Here's the Shop. Tap a piece you like and it pops into your room to try.", target: "storeTab")
        case 2:
            let title = "Shared spaces are for everyone"
            if store.currentRoom != nil {
                if decorating {
                    return Coach(step: 2, title: title, detail: "Tap the green check to finish decorating first.")
                }
                return Coach(step: 2, title: title,
                             detail: "Your friends' rooms are theirs to decorate, but some spaces belong to everyone. Head back to the tree.",
                             target: "back")
            }
            return Coach(step: 2, title: title,
                         detail: "Anyone in your treehouse can decorate the big deck. Tap it to go in.",
                         target: "room-" + Self.bigDeckID)
        default:
            return Coach(step: 3, title: "You can decorate here too!",
                         detail: "The big deck, the café and the reading nook are shared. A friend's room has a lock until they let you in.",
                         button: "Got it")
        }
    }

    private func coachCard(_ coach: Coach) -> some View {
        CoachCard(step: coach.step, title: coach.title, detail: coach.detail, button: coach.button) {
            store.setCoachStep(4)       // "Got it" closes the guide for good
        }
    }

    // MARK: - Activities

    /// A chore from the Activities list: go to its room (if you're not there), then play it.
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
        playing = chore
        miniGames.play(chore,
                       onDone: {
                           store.completeChore(chore)
                           playing = nil
                       },
                       onClose: { playing = nil })
    }

    /// The green check: done with this piece (buying it first if it's being tried on), and done decorating.
    private func finishDecorating() {
        tryingFromShop = false
        selectedID = nil
        selectionAnchor = nil
        if store.tryOn != nil { store.cancelTryOn() }
        decorating = false
        // Guide step 1 is done once your own room has something in it.
        if store.coachStep == 0, inMyRoom, let room = myRoom,
           store.items(in: room.id).contains(where: { $0.id != HouseStore.tryOnID }) {
            store.setCoachStep(1)
            store.reward(coins: 20)
            store.status = "Your room is taking shape! +20 coins"
        }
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
        if store.startTryOn(def, in: room) {
            decorating = true
            selectedID = HouseStore.tryOnID
            tryingFromShop = true
        }
    }

    // MARK: - Top bar

    /// Back / people button, the name sign, and your coins (or Done while decorating).
    private var hud: some View {
        VStack(spacing: 6) {
            // The name sign sits exactly in the middle of the screen, whatever is on either side of it.
            ZStack(alignment: .top) {
                HStack(alignment: .top) {
                    if store.currentRoom != nil {
                        roundButton("chevron.left", label: "Back to the tree") {
                            decorating = false
                            store.enterRoom(nil)
                        }
                        .spotlightTarget("back")
                    } else {
                        // House code, players, permissions, nickname.
                        roundButton("person.2.fill", label: "House settings") { showSettings = true }
                    }
                    Spacer(minLength: 4)
                    VStack(alignment: .trailing, spacing: 10) {
                        CoinPill(coins: store.wallet.coins, scale: 1.15)
                        if !decorating { activitiesButton }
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
            if !decorating, !showStore {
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
            VStack(spacing: 2) {
                Text(store.displayName(of: room))
                    .font(.system(size: 18, weight: .heavy, design: .rounded)).lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let line = store.statusLine(for: room) {
                    Text(line).font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color(hex: "#7A746C")).lineLimit(1)
                }
            }
            .foregroundStyle(ink)
            .padding(.horizontal, 16).padding(.vertical, 7)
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
        VStack(spacing: 2) {
            Text(store.house?.name ?? "Maple Tree")
                .font(.system(size: 22, weight: .heavy, design: .rounded)).lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(line)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(Color(hex: "#7A746C"))
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 18).padding(.vertical, 8)
        .background(sign)
    }

    private func roundButton(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(ink)
                .frame(width: 42, height: 42)
                .background(Circle().fill(cream))
                .overlay(Circle().strokeBorder(wood, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    /// Decorate: ChatGPT's coral pill with the paintbrush. Where you can't decorate (the tree itself, a friend's room,
    /// a shared room you were switched off for) it stays, greyed with a padlock, and tapping it says why.
    private func decorateButton(_ room: Room?) -> some View {
        let allowed = room.map { store.canEdit($0) } ?? false
        return Button {
            if let room, allowed {
                showStore = false
                decorating = true
            } else if let room {
                store.status = store.noPermissionMessage(for: room)
            } else {
                store.status = "Oops, you can't decorate the tree itself. Go into a room first!"
            }
        } label: {
            pillArt(allowed ? "ui_decorate_pill" : "ui_decorate_locked", locked: !allowed)
        }
        .buttonStyle(PressStyleButton())
        .accessibilityLabel(allowed ? "Decorate" : "Decorate, locked")
    }

    /// The Shop: ChatGPT's cream pill with the shop cart.
    private var shopButton: some View {
        Button { tap(.store) } label: { pillArt("ui_shop_pill", locked: false) }
            .buttonStyle(PressStyleButton())
            .accessibilityLabel("Shop")
    }

    /// A pill button's picture, 46 pt tall. The locked Decorate uses its own grey picture if it's there; until then
    /// the coral one, greyed, with a padlock over the brush.
    @ViewBuilder
    private func pillArt(_ name: String, locked: Bool) -> some View {
        if let image = NodeFactory.image(named: name) {
            Image(uiImage: image).resizable().scaledToFit().frame(height: 46)
        } else if let image = NodeFactory.image(named: "ui_decorate_pill") {
            Image(uiImage: image).resizable().scaledToFit().frame(height: 46)
                .grayscale(1).brightness(0.12).opacity(0.9)
                .overlay(alignment: .leading) {
                    Image(systemName: "lock.fill").font(.system(size: 17, weight: .heavy)).foregroundStyle(ink)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color(hex: "#D9D2C8")))
                        .padding(.leading, 9)
                }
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
            selectedID: selectedID)
        return GeometryReader { geo in
            SpriteView(scene: holder.scene)
                .onChange(of: snapshot, initial: true) { _, new in holder.scene.apply(new) }
            // The red X and green check right above the selected piece.
            if decorating, let anchor = selectionAnchor,
               let item = store.items(in: room.id).first(where: { $0.id == selectedID }) {
                selectionBubble(item)
                    .fixedSize()
                    .position(x: min(max(anchor.x, Self.bubbleHalfWidth + 8), geo.size.width - Self.bubbleHalfWidth - 8),
                              y: max(anchor.y - 32, 150))
            }
        }
    }

    /// ✕ and ✓ are the same size, so the pair is centred over the piece (Shannon, 15 Nov).
    private static let bubbleButton: CGFloat = 50
    private static let bubbleHalfWidth: CGFloat = bubbleButton + 5

    /// Red X: take the piece out (a piece being tried on just disappears; anything else goes back to your storage).
    /// Green check: done (a piece being tried on is bought first; its price was on its Shop card).
    private func selectionBubble(_ item: PlacedItem) -> some View {
        let trying = item.id == HouseStore.tryOnID
        let price = item.definition.price
        return HStack(spacing: 10) {
            Button {
                if trying {
                    store.cancelTryOn()
                    selectedID = nil
                    selectionAnchor = nil
                    decorating = false
                    if tryingFromShop {             // back to the Shop, right where they were
                        tryingFromShop = false
                        showStore = true
                    }
                } else {
                    store.putAway(item)
                    selectedID = nil
                    selectionAnchor = nil
                }
            } label: {
                artButton("ui_cancel", size: Self.bubbleButton, fallback: "xmark", color: "#D9503A")
            }
            .buttonStyle(PressStyleButton())
            .accessibilityLabel(trying ? "Don't buy it" : "Put it away")

            Button {
                if trying {
                    if store.buyTryOn() { finishDecorating() }
                } else {
                    finishDecorating()
                }
            } label: {
                artButton("ui_ok", size: Self.bubbleButton, fallback: "checkmark", color: "#5E9E48")
            }
            .buttonStyle(PressStyleButton())
            .accessibilityLabel(trying ? "Buy it for \(price) coins" : "Done")
        }
        .shadow(color: ink.opacity(0.18), radius: 0, y: 2)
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
                .overlay(Circle().strokeBorder(ink, lineWidth: 2))
        }
    }

    /// The wooden name sign used for the tree's and the rooms' titles.
    private var sign: some View {
        RoundedRectangle(cornerRadius: 10)
            .fill(Color(hex: "#F6E7C8"))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(wood, lineWidth: 2.5))
            .shadow(color: .black.opacity(0.15), radius: 2, y: 2)
    }

    /// The game's messages ("Bought the bed!", "Only Ari can decorate this room"...), shown only for a few seconds after
    /// something happens (Shannon, 15 Nov: no sign sitting on screen; "You are the owner" used to stay up for good).
    @ViewBuilder
    private var statusText: some View {
        if let message = toast {
            Text(message)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(ink)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 16).fill(cream).shadow(color: wood.opacity(0.25), radius: 0, y: 3))
                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(wood, lineWidth: 2))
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
    private func decorateSheet(_ room: Room) -> some View {
        let mine = room.kind == .bedroom && room.ownerID == store.uid
        let tab = mine ? trayTab : .furniture
        return VStack(spacing: 8) {
            Capsule().fill(Color(hex: "#DDD3C3")).frame(width: 40, height: 5)
            HStack(spacing: 6) {
                Text("Decorate").font(.system(size: 16, weight: .heavy, design: .rounded))
                Spacer()
                trayTabButton(.furniture, selected: tab)
                if mine { trayTabButton(.space, selected: tab) }       // your own room only
                if selectedID == nil {
                    Button { finishDecorating() } label: {
                        artButton("ui_ok", size: 38, fallback: "checkmark", color: "#5E9E48")
                    }
                    .buttonStyle(PressStyleButton())
                    .accessibilityLabel("Done decorating")
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    if tab == .space {
                        spaceTiles(room)
                    } else {
                        furnitureTiles(room)
                    }
                }
                .padding(.top, 7)
            }
            .frame(height: 92)
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 6)
        .frame(maxWidth: .infinity)
        .background(
            UnevenRoundedRectangle(topLeadingRadius: 24, topTrailingRadius: 24)
                .fill(.white)
                .overlay(UnevenRoundedRectangle(topLeadingRadius: 24, topTrailingRadius: 24).strokeBorder(ink, lineWidth: 2))
                .padding(.bottom, -4)
                .ignoresSafeArea(edges: .bottom))
        .spotlightTarget("tray")
    }

    private func trayTabButton(_ tab: TrayTab, selected: TrayTab) -> some View {
        Button { trayTab = tab } label: {
            Text(tab.rawValue)
                .font(.system(size: 12, weight: .heavy, design: .rounded))
                .foregroundStyle(tab == selected ? .white : ink)
                .padding(.horizontal, 12).padding(.vertical, 5)
                .background(Capsule().fill(tab == selected ? ink : .white))
                .overlay(Capsule().strokeBorder(ink, lineWidth: 2))
        }
        .buttonStyle(.plain)
    }

    /// What's in your storage, in Store order. Tap a tile to put that piece in the room.
    @ViewBuilder
    private func furnitureTiles(_ room: Room) -> some View {
        let owned = ItemCatalog.all.filter { store.wallet.count($0.id) > 0 }
        if owned.isEmpty {
            VStack(spacing: 4) {
                Text("Your storage is empty").font(.system(size: 13, weight: .heavy, design: .rounded))
                Text("Buy furniture in the Shop, or tap a piece in the room and tap the red X to put it away.")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color(hex: "#7A746C"))
                    .multilineTextAlignment(.center)
                Button("Visit the Shop") {
                    decorating = false
                    selectedID = nil
                    showStore = true
                }
                .font(.system(size: 12, weight: .heavy, design: .rounded))
                .foregroundStyle(ink)
                .padding(.horizontal, 12).padding(.vertical, 4)
                .overlay(Capsule().strokeBorder(ink, lineWidth: 2))
                .buttonStyle(.plain)
            }
            .containerRelativeFrame(.horizontal)
        } else {
            ForEach(owned) { def in
                trayTile(picture: def.assetName, name: def.name, selected: false,
                         count: store.wallet.count(def.id), price: nil) {
                    if let id = store.addItem(def, to: room) { selectedID = id }
                }
            }
        }
    }

    /// Kinds of space: the bare deck you start with, then the ones from the Store (locked until bought).
    @ViewBuilder
    private func spaceTiles(_ room: Room) -> some View {
        trayTile(picture: Treehouse.bareDeckPicture, name: "Bare deck", selected: room.space.isEmpty,
                 count: 1, price: nil) {
            store.setSpace(nil, for: room)
        }
        ForEach(Treehouse.kinds) { kind in
            trayTile(picture: kind.outside, name: kind.name, selected: room.space == kind.id,
                     count: 1, price: store.owns(kind) ? nil : kind.price) {
                if store.owns(kind) {
                    store.setSpace(kind, for: room)
                } else {
                    decorating = false
                    selectedID = nil
                    showStore = true
                    store.status = "The \(kind.name) is in the Shop's Spaces aisle"
                }
            }
        }
    }

    private func trayTile(picture: String, name: String, selected: Bool, count: Int, price: Int?,
                          action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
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
                        Text("\(price)").font(.system(size: 10, weight: .heavy, design: .rounded))
                    }
                } else {
                    Text(name).font(.system(size: 10, weight: .heavy, design: .rounded))
                        .lineLimit(1).minimumScaleFactor(0.75)
                }
            }
            .foregroundStyle(ink)
            .padding(.horizontal, 4).padding(.top, 6).padding(.bottom, 4)
            .frame(width: 76, height: 84)
            .background(RoundedRectangle(cornerRadius: 14).fill(selected ? Color(hex: "#FBE3D3") : Color(hex: "#F5EFE3")))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(selected ? Color(hex: "#C4552A") : ink, lineWidth: 2))
            .overlay(alignment: .topTrailing) {
                if count > 1 {
                    Text("×\(count)")
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5).padding(.vertical, 1)
                        .background(Capsule().fill(ink))
                        .offset(x: 5, y: -7)
                }
            }
        }
        .buttonStyle(.plain)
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
                .shadow(color: wood.opacity(0.25), radius: 0, y: 3)
                .overlay(alignment: .topTrailing) {
                    if waiting > 0 {
                        Text("\(waiting)")
                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6).frame(minWidth: 25, minHeight: 25)
                            .background(Capsule().fill(Color(hex: "#C4552A")))
                            .overlay(Capsule().strokeBorder(cream, lineWidth: 2))
                            .offset(x: 7, y: -7)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(waiting > 0 ? "Activities, \(waiting) waiting" : "Activities")
    }

    private func tap(_ tab: Tab) {
        switch tab {
        case .store:
            showStore.toggle()              // tapping Store again closes it
        case .tree:
            showStore = false
            decorating = false
            store.enterRoom(nil)
        case .activities:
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
            .padding(.horizontal, 9).frame(height: 30)
            .background(RoundedRectangle(cornerRadius: 11).fill(configuration.isPressed ? Color(hex: "#F4EEE3") : .clear))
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
