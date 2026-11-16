import SwiftUI

/// The home screen: the treehouse (Shannon's storybook tree picture). Each room sits where it's
/// painted on the tree; tap it to climb in. Players stand at the room they were last in
/// (or at their own room when they're away), so you can see where everyone has been.
///
/// Spots, plaques and standing places come from `tree.spots` in the treehouse catalog,
/// in the tree picture's own pixels (1024 x 2685). The view starts scrolled to the bottom.
struct HouseOverviewView: View {
    @EnvironmentObject var store: HouseStore
    var onEnter: (Room) -> Void
    var onInvite: () -> Void

    private var tree: TreeCatalog.Tree { Treehouse.catalog.tree }

    var body: some View {
        GeometryReader { geo in
            let s = geo.size.width / CGFloat(tree.w)
            let height = CGFloat(tree.h) * s
            ScrollView(showsIndicators: false) {
                    ZStack(alignment: .topLeading) {
                        treePicture
                            .frame(width: geo.size.width, height: height)
                        ForEach(placedRooms) { entry in
                            marker(entry.room, spot: entry.spot, s: s)
                        }
                        ForEach(placedRooms) { entry in
                            kindOutside(entry, s: s)
                        }
                        people(s: s)
                        ForEach(placedRooms) { entry in
                            tapArea(entry.room, spot: entry.spot, s: s)
                            plaque(entry.room)
                                .fixedSize()
                                .position(x: entry.spot.p[0] * s, y: entry.spot.p[1] * s)
                                .onTapGesture { onEnter(entry.room) }
                        }
                        ForEach(emptySpots, id: \.self) { key in
                            if let spot = tree.spots[key] { emptySpot(spot, s: s) }
                        }
                    }
                    .frame(width: geo.size.width, height: height, alignment: .topLeading)
            }
            .defaultScrollAnchor(.bottom)       // start at the bottom of the tree, like the demo
            // No bottom bar any more: the tree runs to the bottom of the screen (Shop and Decorate float on it).
            .contentMargins(.bottom, 0, for: .scrollContent)
        }
        .ignoresSafeArea(edges: .top)
    }

    /// An invisible box over a room's tap area (laid out with padding, not offset, so its frame is really there):
    /// what the first-steps guide spotlights.
    private func marker(_ room: Room, spot: TreeCatalog.Spot, s: CGFloat) -> some View {
        let r = rect(spot.r, s)
        return Color.clear
            .frame(width: r.width, height: r.height)
            .spotlightTarget("room-" + room.id)
            .padding(.leading, max(r.minX, 0))
            .padding(.top, max(r.minY, 0))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// The tree grows with the house: the empty tree, plus the painted room of everyone who lives
    /// here (and the reading nook), cut out of the full tree picture. See Treehouse.grownAreas.
    @ViewBuilder
    private var treePicture: some View {
        if let decks = NodeFactory.image(named: Treehouse.decksTreePicture) {
            Image(uiImage: decks).resizable()           // bare decks at the players' spots
        } else if let image = NodeFactory.image(named: tree.img) {
            if let empty = NodeFactory.image(named: Treehouse.emptyTreePicture) {
                let grown = placedRooms.map(\.key).filter { Treehouse.grownAreas[$0] != nil }.sorted()
                ZStack {
                    Image(uiImage: empty).resizable()
                    ForEach(grown, id: \.self) { key in
                        Image(uiImage: image).resizable()
                            .mask { area(Treehouse.grownAreas[key] ?? []) }
                            .transition(.opacity)
                    }
                }
                .animation(.easeInOut(duration: 0.8), value: grown)
            } else {
                Image(uiImage: image).resizable()
            }
        } else {
            LinearGradient(colors: [Color(hex: "#9CCFEA"), Color(hex: "#CFE8C0")], startPoint: .top, endPoint: .bottom)
        }
    }

    /// A rectangle given in tree pixels, as a mask over the whole tree picture.
    private func area(_ r: [Double]) -> some View {
        GeometryReader { geo in
            let k = geo.size.width / CGFloat(tree.w)
            if r.count == 4 {
                Rectangle()
                    .frame(width: CGFloat(r[2] - r[0]) * k, height: CGFloat(r[3] - r[1]) * k)
                    .offset(x: CGFloat(r[0]) * k, y: CGFloat(r[1]) * k)
            }
        }
    }

    // MARK: Which room goes where

    private struct PlacedRoom: Identifiable {
        let room: Room
        let spot: TreeCatalog.Spot
        let key: String             // tree spot id: home1, home2, home3, deck, cafe, nook
        var id: String { room.id }
    }

    /// Rooms with a painted spot on the tree: shared rooms by their picture, bedrooms by theirs.
    private var placedRooms: [PlacedRoom] {
        var used = Set<String>()
        var result: [PlacedRoom] = []
        for room in store.rooms {
            guard let key = Treehouse.roomInfo(forView: Treehouse.viewID(for: room))?.id,
                  !used.contains(key), let spot = tree.spots[key] else { continue }
            used.insert(key)
            result.append(PlacedRoom(room: room, spot: spot, key: key))
        }
        return result
    }

    /// Bedroom spots nobody lives in yet (shown as "invite a friend" while the house has room).
    private var emptySpots: [String] {
        guard let house = store.house, house.members.count < house.maxPlayers else { return [] }
        let taken = Set(placedRooms.map(\.key))
        return Treehouse.catalog.rooms.filter { !$0.shared && !taken.contains($0.id) }.map(\.id)
    }

    // MARK: Pieces

    /// A room switched to another kind of space (Store → Spaces): its outside is drawn over the
    /// painted room, standing on the same deck. The peach pod's numbers are the demo's
    /// (440 px wide at 765, 2068); the cottage and basket nook use their plaque point the same way.
    @ViewBuilder
    private func kindOutside(_ entry: PlacedRoom, s: CGFloat) -> some View {
        if let kind = Treehouse.kind(of: entry.room), let image = NodeFactory.image(named: kind.outside) {
            let scale = kind.id == "boat" ? 1.24 : 1.0          // the boat's rope frame is open: bigger, to hide the room behind
            let width = CGFloat(440 * entry.spot.k * scale) * s
            let height = width * image.size.height / max(image.size.width, 1)
            let bottom = CGFloat(entry.spot.p[1] - 3 + (kind.id == "boat" ? 18 : 0)) * s
            Image(uiImage: image).resizable()
                .frame(width: width, height: height)
                .position(x: CGFloat(entry.spot.p[0] - 8) * s, y: bottom - height / 2)
                .allowsHitTesting(false)
        }
    }

    private func tapArea(_ room: Room, spot: TreeCatalog.Spot, s: CGFloat) -> some View {
        let r = rect(spot.r, s)
        return Button { onEnter(room) } label: {
            Color.white.opacity(0.001)
        }
        .buttonStyle(.plain)
        .frame(width: r.width, height: r.height)
        .offset(x: r.minX, y: r.minY)
        .accessibilityLabel(store.displayName(of: room))
    }

    private func plaque(_ room: Room) -> some View {
        HStack(spacing: 6) {
            if room.kind == .bedroom {
                AvatarFace(look: store.displayLook(of: room.ownerID), size: 20)
            } else {
                Circle().fill(Color(hex: "#7FA36B")).frame(width: 12, height: 12)
                    .overlay(Circle().strokeBorder(Color(hex: "#3B3D40"), lineWidth: 1.5))
            }
            Text(store.displayName(of: room))
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(Color(hex: "#3B3D40"))
            if !store.canEdit(room) {
                Image(systemName: "lock.fill").font(.caption2).foregroundStyle(Color(hex: "#7A746C"))
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(Capsule().fill(Color(hex: "#FFFDF7")).shadow(color: .black.opacity(0.12), radius: 2, y: 2))
        .overlay(Capsule().strokeBorder(Color(hex: "#5A3D29"), lineWidth: 2))
    }

    private func emptySpot(_ spot: TreeCatalog.Spot, s: CGFloat) -> some View {
        Button(action: onInvite) {
            Label("Invite a friend", systemImage: "person.badge.plus")
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(Color(hex: "#5A3D29"))
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(Capsule().fill(Color(hex: "#FFFDF7").opacity(0.9)))
                .overlay(Capsule().strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [5])).foregroundStyle(Color(hex: "#5A3D29")))
        }
        .buttonStyle(.plain)
        .fixedSize()
        .position(x: spot.p[0] * s, y: spot.p[1] * s)
    }

    /// Everyone in the house, standing at the room they were last in (or their own room).
    private func people(s: CGFloat) -> some View {
        let placed = placedRooms
        var byKey: [String: [String]] = [:]
        for member in store.house?.members ?? [] {
            let lastRoom = member == store.uid ? nil : store.presence[member]?.roomID
            let roomID = placed.contains(where: { $0.room.id == lastRoom }) ? lastRoom! : GameConfig.bedroomID(for: member)
            guard let key = placed.first(where: { $0.room.id == roomID })?.key else { continue }
            byKey[key, default: []].append(member)
        }
        return ForEach(Array(byKey.keys).sorted(), id: \.self) { key in
            if let spot = tree.spots[key] {
                ForEach(Array((byKey[key] ?? []).prefix(spot.s.count).enumerated()), id: \.element) { pair in
                    character(pair.element, at: spot.s[pair.offset], k: spot.k, s: s)
                }
            }
        }
    }

    @ViewBuilder
    private func character(_ member: String, at point: [Double], k: Double, s: CGFloat) -> some View {
        let look = Treehouse.look(forMemberIndex: store.lookIndex(of: member))
        if let avatar = Optional(store.displayLook(of: member)) {
            // Their character (one of the five): a little wider than the design's three, to stand as tall.
            let image = AvatarArt.image(avatar)
            let width = CGFloat(112 * k) * s
            let height = width * image.size.height / max(image.size.width, 1)
            Image(uiImage: image).resizable()
                .frame(width: width, height: height)
                .position(x: point[0] * s, y: point[1] * s - height / 2)
                .allowsHitTesting(false)
        } else if let image = NodeFactory.image(named: look.id) {
            let width = CGFloat(105 * k) * s
            let height = width * image.size.height / max(image.size.width, 1)
            Image(uiImage: image).resizable()
                .frame(width: width, height: height)
                .position(x: point[0] * s, y: point[1] * s - height / 2)
                .allowsHitTesting(false)
        }
    }

    // MARK: Helpers

    private func rect(_ r: [Double], _ s: CGFloat) -> CGRect {
        CGRect(x: r[0] * s, y: r[1] * s, width: (r[2] - r[0]) * s, height: (r[3] - r[1]) * s)
    }

    private func initial(of uid: String) -> String {
        String((store.house?.name(of: uid) ?? "?").prefix(1)).uppercased()
    }

    private func avatarColor(_ uid: String) -> String {
        let colors = ["#D9A834", "#E07A5F", "#5B7FA6", "#7FA36B", "#B07AC0"]
        return colors[store.lookIndex(of: uid) % colors.count]
    }
}

extension Color {
    init(hex: String) {
        self.init(uiColor: UIColor(hex: hex))
    }
}
