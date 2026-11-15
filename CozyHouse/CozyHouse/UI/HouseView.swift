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

    private let ink = Color(hex: "#3B3D40")
    private let wood = Color(hex: "#5A3D29")
    private let cream = Color(hex: "#FFFDF7")
    private let accent = Color(hex: "#E9763D")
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
                    .padding(.horizontal, 12)
                    .padding(.top, 104)
                    .padding(.bottom, tabBarHeight + 30)
                    .frame(maxHeight: .infinity, alignment: store.currentRoom == nil ? .bottom : .top)
                    .transition(.opacity)
            }

            if showStore {
                Color(hex: "#281E14").opacity(0.12)
                    .ignoresSafeArea()
                    .onTapGesture { showStore = false }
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
        .background(Color(hex: "#F5EFE3").ignoresSafeArea())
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
            ContentUnavailableView(tab.rawValue, systemImage: tab.icon,
                                   description: Text("Coming soon."))
                .presentationDetents([.medium])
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
        VStack(spacing: 6) {
            HStack(alignment: .top) {
                if store.currentRoom != nil {
                    roundButton("chevron.left", label: "Back to the tree") {
                        Sound.play("sfx_door_close")
                        decorating = false
                        store.enterRoom(nil)
                    }
                } else {
                    // House code, players, permissions, nickname.
                    roundButton("person.2.fill", label: "House settings") { showSettings = true }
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
                        Text("Done")
                            .font(.system(size: 15, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14).frame(height: 34)
                            .background(RoundedRectangle(cornerRadius: 12).fill(accent))
                            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(wood, lineWidth: 2))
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
        .padding(.horizontal, 12)
        .padding(.top, 4)
        .padding(.bottom, decorating ? 0 : tabBarHeight + 14)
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
        } else {
            // Tap the tree's name to see all your houses, switch, or join/create another.
            Button { showHouses = true } label: {
                VStack(spacing: 2) {
                    Text(store.house?.name ?? "Maple Tree")
                        .font(.system(size: 22, weight: .heavy, design: .rounded)).lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(store.myHouses.count > 1 ? "\(store.myHouses.count) TREES · TAP TO SWITCH" : "OUR TREE · \(store.house?.id ?? "")")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(hex: "#7A746C"))
                }
                .foregroundStyle(ink)
                .padding(.horizontal, 18).padding(.vertical, 8)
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
                .background(Circle().fill(cream))
                .overlay(Circle().strokeBorder(wood, lineWidth: 2))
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
            Label("Decorate", systemImage: store.canEdit(room) ? "paintbrush.fill" : "lock.fill")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(Capsule().fill(store.canEdit(room) ? accent : Color.gray))
                .overlay(Capsule().strokeBorder(wood, lineWidth: 2))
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
        .padding(.horizontal, 10).padding(.vertical, 4)
        .background(Capsule().fill(cream.opacity(0.85)))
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
            .foregroundStyle(Color(hex: "#C4552A"))
        }
        .font(.system(size: 12, weight: .heavy, design: .rounded))
        .buttonStyle(BubbleButtonStyle())
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 16).fill(.white).shadow(color: ink.opacity(0.15), radius: 0, y: 4))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(ink, lineWidth: 2))
    }

    /// The wooden name sign used for the tree's and the rooms' titles.
    private var sign: some View {
        RoundedRectangle(cornerRadius: 10)
            .fill(Color(hex: "#F6E7C8"))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(wood, lineWidth: 2.5))
            .shadow(color: .black.opacity(0.15), radius: 2, y: 2)
    }

    private var statusText: some View {
        Text(store.status)
            .font(.caption)
            .foregroundStyle(ink)
            .lineLimit(2)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Capsule().fill(cream.opacity(0.85)))
            .padding(.bottom, 6)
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
    }

    private func trayTabButton(_ tab: TrayTab, selected: TrayTab) -> some View {
        Button { Haptics.selection(); Sound.play("ui_tab"); trayTab = tab } label: {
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
                Text("Buy furniture in the Store, or tap a piece in the room and choose “Put away”.")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color(hex: "#7A746C"))
                    .multilineTextAlignment(.center)
                Button("Visit the Store") {
                    Sound.play("shop_open")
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

    private var tabBar: some View {
        HStack(alignment: .bottom) {
            tabButton(.store, active: showStore)
            Button { tap(.tree) } label: {
                VStack(spacing: 2) {
                    Image(systemName: Tab.tree.icon)
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(Color(hex: "#7FA36B"))
                    Text(Tab.tree.rawValue).font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(ink)
                }
                .frame(width: 72, height: 72)
                .background(Circle().fill(cream))
                .overlay(Circle().strokeBorder(store.currentRoom == nil && !showStore ? accent : Color(hex: "#E3DACB"), lineWidth: 3))
                .offset(y: -12)
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity)
            tabButton(.activities, active: false)
        }
        .frame(height: tabBarHeight, alignment: .bottom)
        .background(cream.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(Color(hex: "#E3DACB")).frame(height: 1.5) }
    }

    private func tabButton(_ tab: Tab, active: Bool) -> some View {
        Button { tap(tab) } label: {
            VStack(spacing: 4) {
                Image(systemName: tab.icon).font(.title3)
                Text(tab.rawValue).font(.system(size: 13, weight: .bold, design: .rounded))
                Capsule().fill(active ? accent : .clear).frame(width: 26, height: 3)
            }
            .frame(maxWidth: .infinity)
            .foregroundStyle(active ? accent : ink)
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
