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

    // Rumik's onboarding colours (see TreeStyle.swift).
    private let ink = TH.brown
    private let wood = TH.honey
    private let cream = TH.card
    private let accent = TH.brown
    private let tabBarHeight: CGFloat = 64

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
                .opacity(showStore ? 0 : 1)
                .allowsHitTesting(!showStore)

            // The first-steps guide for new players: above the tabs on the tree, under the name sign in a room.
            if store.coachStep != nil, !showStore {
                CoachCard(decorating: decorating,
                          onOpenStore: {
                              decorating = false
                              selectedID = nil
                              showStore = true
                          },
                          onInvite: { showInvite = true })
                    .environmentObject(store)
                    .padding(.horizontal, 20)
                    .padding(.top, 112)
                    .padding(.bottom, tabBarHeight + 30)
                    .frame(maxHeight: .infinity, alignment: store.currentRoom == nil ? .bottom : .top)
                    .transition(.opacity)
            }

            if showStore {
                Color(hex: "#5A3C1E").opacity(0.14)
                    .ignoresSafeArea()
                    .onTapGesture { Sound.play("ui_sheet_down"); showStore = false }
                GeometryReader { geo in
                    StoreView(onClose: { showStore = false })
                        .environmentObject(store)
                        .padding(.top, geo.size.height * 0.2)
                }
                .padding(.bottom, tabBarHeight)
                .transition(.move(edge: .bottom))
            }

            if let room = store.currentRoom, decorating, store.canEdit(room) {
                decorateSheet(room)
                    .transition(.move(edge: .bottom))
            } else {
                tabBar
            }
        }
        .animation(.easeOut(duration: 0.25), value: showStore)
        .animation(.easeOut(duration: 0.25), value: decorating)
        .animation(.easeOut(duration: 0.25), value: store.coachStep)
        .background(TH.page.ignoresSafeArea())
        .onChange(of: musicTrack, initial: true) { _, track in Sound.shared.music(track) }
        .sheet(isPresented: $showSettings) {
            HouseSettingsView().environmentObject(store)
        }
        .sheet(isPresented: $showHouses) {
            LobbyView(onDone: { showHouses = false }).environmentObject(store)
        }
        .sheet(isPresented: $showInvite) {
            InviteSheet(onCopied: {
                showInvite = false
                if store.coachStep == 2 { store.setCoachStep(3) }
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
        .onAppear {
            holder.scene.onSelect = { id in selectedID = id }
            holder.scene.onMove = { item, origin, surface in store.moveItem(item, to: origin, on: surface) }
            holder.scene.onSelectionAnchor = { point in selectionAnchor = point }
        }
        .onChange(of: decorating) { _, on in
            store.setDecorating(on)
            updateCoach()
        }
        .onChange(of: myRoomItemCount) { _, _ in updateCoach() }
        .onChange(of: store.purchases) { _, _ in
            if store.coachStep == 1 { store.setCoachStep(2) }       // guide step 2: bought something
        }
        .onChange(of: store.currentRoomID) { _, _ in
            selectedID = nil
            selectionAnchor = nil
        }
    }

    // MARK: - First steps

    private var myRoomItemCount: Int { store.items(in: GameConfig.bedroomID(for: store.uid)).count }

    /// Guide step 1 is done once your room has something in it and you've tapped Done.
    private func updateCoach() {
        guard store.coachStep == 0, !decorating, myRoomItemCount > 0 else { return }
        store.setCoachStep(1)
        store.reward(coins: 20)
        store.status = "Your room is taking shape! +20 coins"
    }

    // MARK: - Top bar

    /// The tree's tune at home, each room's own tune inside, the Store's while it's open.
    private var musicTrack: Sound.Track {
        if showStore { return .store }
        guard let room = store.currentRoom else { return .tree }
        return Sound.track(for: room)
    }

    /// Back / people button, the name sign, and your coins (or Done while decorating).
    private var hud: some View {
        VStack(spacing: 12) {
            HStack(alignment: .top) {
                if store.currentRoom != nil {
                    roundButton("chevron.left", label: "Back to the tree") {
                        Sound.play("sfx_door_close")
                        decorating = false
                        store.enterRoom(nil)
                    }
                } else {
                    // House code, players, permissions, nickname.
                    roundButton("person.2.fill", label: "House settings") { Sound.play("ui_sheet_up"); showSettings = true }
                }
                Spacer(minLength: 4)
                nameSign
                Spacer(minLength: 4)
                if decorating, store.currentRoom != nil {
                    Button {
                        Sound.play("deco_off")
                        decorating = false
                        selectedID = nil
                    } label: {
                        THButtonLabel(title: "Done", size: 16, height: 36)
                    }
                    .buttonStyle(.plain)
                } else {
                    CoinPill(coins: store.wallet.coins)
                        .padding(.top, 2)
                }
            }
            if let room = store.currentRoom, !decorating {
                roomSwitcher(room)
            }
            Spacer()
            if let room = store.currentRoom, !decorating {
                HStack(alignment: .bottom) {
                    statusText
                    Spacer()
                    decorateButton(room)
                }
            } else if store.currentRoom == nil, store.coachStep == nil {
                statusText          // (the guide card sits here while it's showing)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, decorating ? 0 : tabBarHeight + 22)
    }

    @ViewBuilder
    private var nameSign: some View {
        if let room = store.currentRoom {
            VStack(spacing: 4) {
                Text(store.displayName(of: room))
                    .font(OB.title(19)).lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let line = store.statusLine(for: room) {
                    Text(line).font(OB.text(11))
                        .foregroundStyle(TH.soft).lineLimit(1)
                }
            }
            .foregroundStyle(ink)
            .padding(.horizontal, 24).padding(.vertical, 11)
            .background(sign)
        } else {
            // Tap the tree's name to see all your houses, switch, or join/create another.
            Button { Sound.play("ui_sheet_up"); showHouses = true } label: {
                VStack(spacing: 4) {
                    Text(store.house?.name ?? "Maple Tree")
                        .font(OB.title(21)).lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(store.myHouses.count > 1 ? "\(store.myHouses.count) TREES · TAP TO SWITCH" : "OUR TREE · \(store.house?.id ?? "")")
                        .font(OB.text(10)).kerning(1.4)
                        .foregroundStyle(TH.soft)
                }
                .foregroundStyle(ink)
                .padding(.horizontal, 26).padding(.vertical, 12)
                .background(sign)
            }
            .buttonStyle(.plain)
        }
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

    private func decorateButton(_ room: Room) -> some View {
        Button {
            if store.canEdit(room) {
                Haptics.light()
                Sound.play("deco_on")
                showStore = false
                decorating = true
            } else {
                Haptics.warning()
                Sound.play("ui_warn")
                store.status = store.noPermissionMessage(for: room)
            }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: store.canEdit(room) ? "paintbrush.fill" : "lock.fill")
                    .font(.system(size: 14, weight: .bold))
                Text("Decorate").font(OB.title(17)).padding(.top, 2)
            }
            .foregroundStyle(store.canEdit(room) ? TH.butter : TH.card)
            .padding(.horizontal, 22).frame(height: 48)
            .background(Capsule().fill(store.canEdit(room) ? TH.brown : TH.off).shadow(color: TH.shadow, radius: 8, y: 4))
            .accessibilityLabel("Decorate")
        }
        .buttonStyle(.plain)
    }

    /// ●○○  flips through the rooms in house order.
    private func roomSwitcher(_ room: Room) -> some View {
        let rooms = store.rooms
        let index = rooms.firstIndex(where: { $0.id == room.id }) ?? 0
        return HStack(spacing: 12) {
            Button { go(rooms, index - 1) } label: { Image(systemName: "chevron.left.circle.fill") }
                .disabled(index == 0)
            HStack(spacing: 6) {
                ForEach(Array(rooms.enumerated()), id: \.element.id) { pair in
                    Circle()
                        .fill(pair.offset == index ? ink : ink.opacity(0.25))
                        .frame(width: 7, height: 7)
                        .onTapGesture { go(rooms, pair.offset) }
                        .accessibilityLabel(store.displayName(of: pair.element))
                }
            }
            Button { go(rooms, index + 1) } label: { Image(systemName: "chevron.right.circle.fill") }
                .disabled(index >= rooms.count - 1)
        }
        .font(.title3)
        .foregroundStyle(ink)
        .padding(.horizontal, 16).padding(.vertical, 7)
        .background(Capsule().fill(cream.opacity(0.92)))
        .overlay(Capsule().strokeBorder(wood, lineWidth: 1.5))
    }

    private func go(_ rooms: [Room], _ i: Int) {
        guard rooms.indices.contains(i) else { return }
        Haptics.selection()
        Sound.play("ui_swipe")
        if !store.canEdit(rooms[i]) { decorating = false }
        store.enterRoom(rooms[i].id)
    }

    private func sceneView(_ room: Room) -> some View {
        let snapshot = RoomSnapshot(
            room: room,
            items: store.items(in: room.id),
            // You walk around too, labeled "me"; other players in this room show with their names.
            // Whoever is decorating stands still with the thinking expression.
            visitors: [.init(id: store.uid, name: "me", lookIndex: store.lookIndex(of: store.uid),
                             avatar: store.myLook, thinking: decorating && store.canEdit(room))]
                + store.visitors(in: room.id).map {
                    .init(id: $0.id, name: $0.name, lookIndex: store.lookIndex(of: $0.id),
                          avatar: $0.look, thinking: store.isDecorating($0.id))
                },
            editable: store.canEdit(room) && decorating,
            selectedID: selectedID)
        return GeometryReader { geo in
            SpriteView(scene: holder.scene)
                .onChange(of: snapshot, initial: true) { _, new in holder.scene.apply(new) }
            // "Flip · Put away" right above the selected piece, as in the demo.
            if decorating, let anchor = selectionAnchor,
               let item = store.items(in: room.id).first(where: { $0.id == selectedID }) {
                selectionBubble(item)
                    .fixedSize()
                    .position(x: min(max(anchor.x, 80), geo.size.width - 80),
                              y: max(anchor.y - 26, 150))
            }
        }
    }

    private func selectionBubble(_ item: PlacedItem) -> some View {
        HStack(spacing: 2) {
            Button("Flip") { Haptics.selection(); Sound.play("deco_flip"); store.flipItem(item) }
                .foregroundStyle(ink)
            Button("Put away") {
                Haptics.light()
                Sound.play("deco_putaway")
                store.putAway(item)
                selectedID = nil
                selectionAnchor = nil
            }
            .foregroundStyle(TH.danger)
        }
        .font(OB.title(14, heavy: false))
        .buttonStyle(BubbleButtonStyle())
        .padding(6)
        .thCard(radius: 18)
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

    private var statusText: some View {
        Text(store.status)
            .font(OB.text(13))
            .foregroundStyle(ink)
            .lineLimit(2)
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .background(Capsule().fill(cream.opacity(0.92)))
            .overlay(Capsule().strokeBorder(wood, lineWidth: 1.5))
            .padding(.bottom, 6)
    }

    // MARK: - Decorate sheet

    /// A short sheet at the bottom, like the demo: only what's in your storage, one row of tiles.
    /// The tab bar steps aside while it's open, so most of the room stays visible.
    private func decorateSheet(_ room: Room) -> some View {
        let mine = room.kind == .bedroom && room.ownerID == store.uid
        let tab = mine ? trayTab : .furniture
        return VStack(spacing: 12) {
            Capsule().fill(TH.honey).frame(width: 40, height: 5)
            HStack(spacing: 6) {
                Text("Decorate").font(OB.title(19))
                Spacer()
                trayTabButton(.furniture, selected: tab)
                if mine { trayTabButton(.space, selected: tab) }       // your own room only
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

    /// What's in your storage, in Store order. Tap a tile to put that piece in the room.
    @ViewBuilder
    private func furnitureTiles(_ room: Room) -> some View {
        let owned = ItemCatalog.all.filter { store.wallet.count($0.id) > 0 }
        if owned.isEmpty {
            VStack(spacing: 4) {
                Text("Your storage is empty").font(OB.title(15))
                Text("Buy furniture in the Store, or tap a piece in the room and choose “Put away”.")
                    .font(OB.text(11.5))
                    .foregroundStyle(TH.soft)
                    .multilineTextAlignment(.center)
                Button {
                    Sound.play("shop_open")
                    decorating = false
                    selectedID = nil
                    showStore = true
                } label: {
                    THButtonLabel(title: "Visit the Store", size: 13, height: 30)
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

    /// Kinds of space: the room as painted, then the ones from the Store (locked until bought).
    @ViewBuilder
    private func spaceTiles(_ room: Room) -> some View {
        let base = Treehouse.roomInfo(forView: Treehouse.viewID(for: room))
        trayTile(picture: basePicture(room), name: (base?.label ?? "room").capitalized, selected: room.space.isEmpty,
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
                    showStore = true
                    store.status = "The \(kind.name) is in the Store's Spaces aisle"
                }
            }
        }
    }

    /// Picture for "the room as painted": the peach pod has an outside picture; the others use their room picture.
    private func basePicture(_ room: Room) -> String {
        let view = Treehouse.viewID(for: room)
        return view == "pod" ? "c2s_kind_pod" : (Treehouse.catalog.views[view]?.img ?? "")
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

    // MARK: - Tab bar

    private var tabBar: some View {
        HStack(alignment: .bottom) {
            tabButton(.store, active: showStore)
            Button { tap(.tree) } label: {
                let here = store.currentRoom == nil && !showStore
                VStack(spacing: 2) {
                    Image(systemName: Tab.tree.icon)
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(TH.sage)
                    Text(Tab.tree.rawValue).font(OB.title(13, heavy: false))
                        .foregroundStyle(ink)
                }
                .frame(width: 72, height: 72)
                .background(Circle().fill(here ? TH.butter : TH.panel))
                .overlay(Circle().strokeBorder(TH.page, lineWidth: 4))
                .overlay(Circle().strokeBorder(wood, lineWidth: 2.5).padding(-2))
                .shadow(color: TH.shadow, radius: 8, y: 4)
                .offset(y: -12)
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity)
            tabButton(.activities, active: false)
        }
        .padding(.horizontal, 14)
        .frame(height: tabBarHeight, alignment: .bottom)
        .background(
            UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28)
                .fill(wood)
                .shadow(color: TH.shadow, radius: 10, y: -3)
                .ignoresSafeArea(edges: .bottom))
    }

    private func tabButton(_ tab: Tab, active: Bool) -> some View {
        Button { tap(tab) } label: {
            // Cream icons on the honey bar; the open tab sits on a light chip, as in the creator.
            VStack(spacing: 3) {
                Image(systemName: tab.icon).font(.title3)
                Text(tab.rawValue).font(OB.title(13, heavy: false))
            }
            .foregroundStyle(active ? ink : TH.butter)
            .frame(width: 86, height: 52)
            .background(RoundedRectangle(cornerRadius: 14).fill(active ? TH.panel : .clear))
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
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
            comingSoon = tab
        }
    }
}

/// The plain text buttons inside the "Flip · Put away" bubble.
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
