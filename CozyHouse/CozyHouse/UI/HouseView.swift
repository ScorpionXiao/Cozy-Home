import SwiftUI
import SpriteKit

/// The main game screen (portrait). Starts on the house overview; tap a room to go inside.
///
/// Inside a room: "‹ Home" and the room name on top, dots + arrows to flip between rooms,
/// the room itself, and the bottom tab bar. Decorate mode shows the grids and the item palette.
struct HouseView: View {
    @EnvironmentObject var store: HouseStore
    @StateObject private var holder = SceneHolder()
    @State private var selectedID: String?
    @State private var showSettings = false
    @State private var showHouses = false
    @State private var decorating = false
    @State private var comingSoon: Tab?

    enum Tab: String, Identifiable {
        case home = "Home", decorate = "Decorate", shop = "Shop", chores = "Chores", bento = "Bento"
        var id: String { rawValue }
        var icon: String {
            switch self {
            case .home: return "house"
            case .decorate: return "sofa"
            case .shop: return "bag"
            case .chores: return "checklist"
            case .bento: return "gift"
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                if let room = store.currentRoom {
                    roomScreen(room)
                        .transition(.scale(scale: 0.9).combined(with: .opacity))
                } else {
                    overviewScreen
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(.easeInOut(duration: 0.25), value: store.currentRoomID)
            tabBar
        }
        .background(Color(uiColor: SKColor(hex: "#F4EFE6")).ignoresSafeArea())
        .sheet(isPresented: $showSettings) {
            HouseSettingsView().environmentObject(store)
        }
        .sheet(isPresented: $showHouses) {
            LobbyView(onDone: { showHouses = false }).environmentObject(store)
        }
        .sheet(item: $comingSoon) { tab in
            ContentUnavailableView(tab.rawValue, systemImage: tab.icon,
                                   description: Text("Coming soon. This tab is a placeholder so the layout matches the design."))
                .presentationDetents([.medium])
        }
        .onAppear {
            holder.scene.onSelect = { id in selectedID = id }
            holder.scene.onMove = { item, origin, surface in store.moveItem(item, to: origin, on: surface) }
        }
        .onChange(of: store.currentRoomID) { _, _ in selectedID = nil }
    }

    // MARK: - Overview

    private var overviewScreen: some View {
        VStack(spacing: 0) {
            HStack {
                // Tap the house name to see all your houses, switch, or join/create another.
                Button { showHouses = true } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            Text(store.house?.name ?? "Our House").font(.title2.bold())
                            Image(systemName: "chevron.down.circle.fill").font(.subheadline)
                        }
                        Text(store.myHouses.count > 1 ? "\(store.myHouses.count) houses · tap to switch" : "Tap a room to go in")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
                Spacer()
                codeButton
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            HouseOverviewView(onEnter: { room in store.enterRoom(room.id) },
                              onInvite: { showSettings = true })
            statusText
        }
    }

    // MARK: - Inside a room

    private func roomScreen(_ room: Room) -> some View {
        VStack(spacing: 8) {
            ZStack {
                VStack(spacing: 2) {
                    Text(store.displayName(of: room)).font(.title3.bold()).lineLimit(1)
                    if let line = store.statusLine(for: room) {
                        Text(line).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                .padding(.horizontal, 90)
                HStack {
                    Button {
                        decorating = false
                        store.enterRoom(nil)
                    } label: {
                        Text("‹ Home").font(.subheadline.bold())
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .overlay(Capsule().strokeBorder(Color.primary, lineWidth: 2))
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    codeButton
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 4)

            roomSwitcher(room)

            sceneView(room)
                .clipShape(RoundedRectangle(cornerRadius: 22))
                .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(.white, lineWidth: 4))
                .shadow(color: .black.opacity(0.08), radius: 6, y: 2)
                .padding(.horizontal, 12)

            if decorating && store.canEdit(room) {
                decoratePanel(room)
                    .padding(.horizontal, 12)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else {
                statusText
            }
        }
        .animation(.easeInOut(duration: 0.2), value: decorating)
    }

    /// ‹  ● ○ ○  ›  flips through the rooms in house order.
    private func roomSwitcher(_ room: Room) -> some View {
        let rooms = store.rooms
        let index = rooms.firstIndex(where: { $0.id == room.id }) ?? 0
        return HStack(spacing: 14) {
            Button { go(rooms, index - 1) } label: { Image(systemName: "chevron.left.circle") }
                .disabled(index == 0)
            HStack(spacing: 6) {
                ForEach(Array(rooms.enumerated()), id: \.element.id) { pair in
                    Circle()
                        .fill(pair.offset == index ? Color.primary : Color.secondary.opacity(0.35))
                        .frame(width: 7, height: 7)
                        .onTapGesture { go(rooms, pair.offset) }
                        .accessibilityLabel(store.displayName(of: pair.element))
                }
            }
            Button { go(rooms, index + 1) } label: { Image(systemName: "chevron.right.circle") }
                .disabled(index >= rooms.count - 1)
        }
        .font(.title3)
        .foregroundStyle(.primary)
    }

    private func go(_ rooms: [Room], _ i: Int) {
        guard rooms.indices.contains(i) else { return }
        if !store.canEdit(rooms[i]) { decorating = false }
        store.enterRoom(rooms[i].id)
    }

    private func sceneView(_ room: Room) -> some View {
        let snapshot = RoomSnapshot(
            room: room,
            items: store.items(in: room.id),
            // You walk around too, labeled "me"; other players in this room show with their names.
            visitors: [.init(id: store.uid, name: "me")] + store.visitors(in: room.id).map { .init(id: $0.id, name: $0.name) },
            editable: store.canEdit(room) && decorating,
            selectedID: selectedID)
        return SpriteView(scene: holder.scene)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onChange(of: snapshot, initial: true) { _, new in holder.scene.apply(new) }
    }

    private var codeButton: some View {
        Button {
            showSettings = true
        } label: {
            Label(store.house?.id ?? "", systemImage: "person.2.fill")
                .font(.footnote.monospaced().bold())
                .padding(.horizontal, 12).padding(.vertical, 8)
                .overlay(Capsule().strokeBorder(Color.primary, lineWidth: 2))
        }
        .buttonStyle(.plain)
    }

    private var statusText: some View {
        Text(store.status)
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(2)
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
    }

    // MARK: - Decorate mode

    private func decoratePanel(_ room: Room) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let item = store.items(in: room.id).first(where: { $0.id == selectedID }) {
                selectionBar(item)
            } else {
                Text("Tap an item to add it. Drag things around: furniture goes on the floor or up on the loft, wall items on any wall.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(ItemCatalog.items(for: room.kind)) { def in paletteButton(def, room: room) }
                }
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color.white.opacity(0.7)))
    }

    private func selectionBar(_ item: PlacedItem) -> some View {
        HStack {
            VStack(alignment: .leading) {
                Text(item.definition.name).font(.subheadline.bold())
                Text("Last moved by \(item.lastEditor)").font(.caption2).foregroundStyle(.secondary)
            }
            Spacer()
            if !item.surface.isWall {
                Button { store.rotateItem(item) } label: { Image(systemName: "rotate.right") }
                    .buttonStyle(.bordered)
            }
            Button(role: .destructive) {
                store.deleteItem(item)
                selectedID = nil
            } label: { Image(systemName: "trash") }
                .buttonStyle(.bordered)
            Button("Done") { selectedID = nil }
                .buttonStyle(.borderedProminent)
        }
    }

    private func paletteButton(_ def: ItemDefinition, room: Room) -> some View {
        Button {
            if let id = store.addItem(def, to: room) { selectedID = id }
        } label: {
            VStack(spacing: 4) {
                ItemSwatch(def: def).frame(width: 40, height: 40)
                Text(def.name).font(.caption2).lineLimit(1)
            }
            .frame(width: 64)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.secondary.opacity(0.1)))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Tab bar

    private var tabBar: some View {
        HStack {
            ForEach([Tab.home, .decorate, .shop, .chores, .bento]) { tab in
                Button { tap(tab) } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.icon).font(.title3)
                        Text(tab.rawValue).font(.caption2.bold())
                    }
                    .frame(maxWidth: .infinity)
                    .foregroundStyle(isActive(tab) ? Color.accentColor : Color.primary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 10)
        .padding(.bottom, 4)
        .background(Color.white.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Divider() }
    }

    private func isActive(_ tab: Tab) -> Bool {
        switch tab {
        case .home: return store.currentRoom == nil
        case .decorate: return decorating && store.currentRoom != nil
        default: return false
        }
    }

    private func tap(_ tab: Tab) {
        switch tab {
        case .home:
            decorating = false
            store.enterRoom(nil)
        case .decorate:
            if let room = store.currentRoom {
                if store.canEdit(room) {
                    decorating.toggle()
                    if !decorating { selectedID = nil }
                } else {
                    store.status = store.noPermissionMessage(for: room)
                }
            } else {
                // From the overview, Decorate opens your own bedroom.
                store.enterRoom(GameConfig.bedroomID(for: store.uid))
                decorating = true
            }
        default:
            comingSoon = tab
        }
    }
}

/// Palette icon: the real art if it exists, otherwise the placeholder color.
struct ItemSwatch: View {
    let def: ItemDefinition

    var body: some View {
        if let image = NodeFactory.image(named: def.assetName) {
            Image(uiImage: image).resizable().scaledToFit()
        } else {
            let color = Color(uiColor: SKColor(hex: def.placeholderColor))
            switch def.placeholderShape {
            case .circle: Circle().fill(color)
            case .box: RoundedRectangle(cornerRadius: 4).fill(color)
            case .rounded: RoundedRectangle(cornerRadius: 10).fill(color)
            }
        }
    }
}

/// Keeps one SpriteKit scene alive for the whole house screen.
final class SceneHolder: ObservableObject {
    let scene = RoomScene(size: CGSize(width: 400, height: 600))
}
