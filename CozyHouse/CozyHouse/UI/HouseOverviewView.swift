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
    /// A space from the Shop being tried on your own deck (Shannon, 15 Nov): drawn there in place of what's there, with
    /// ✕ (put it back) and ✓ (buy it and switch to it) above it.
    var trial: (kind: Treehouse.Kind, roomID: String)? = nil
    /// A room to bring into view (your deck while the tree's Decorate tray is open).
    var focusRoomID: String? = nil
    /// The room whose space was just bought: it hops and sparkles from `sparkleStart`.
    var sparkleRoomID: String? = nil
    var sparkleStart: Date? = nil
    var onCancelTrial: () -> Void = {}
    var onConfirmTrial: () -> Void = {}
    /// Where the space being tried stands on screen (global points), for the coins that fly into it when it's bought.
    var onTrialSpot: (CGRect) -> Void = { _ in }

    private var tree: TreeCatalog.Tree { Treehouse.homeTree }

    var body: some View {
        GeometryReader { geo in
            // A tall tree fills the width and scrolls; a one-screen tree (the forest clearing) fills the height and
            // is cropped evenly at the sides.
            let oneScreen = CGFloat(tree.h / tree.w) < geo.size.height / max(geo.size.width, 1)
            let s = oneScreen ? geo.size.height / CGFloat(tree.h) : geo.size.width / CGFloat(tree.w)
            let width = CGFloat(tree.w) * s
            let height = CGFloat(tree.h) * s
            ScrollViewReader { reader in
            ScrollView(showsIndicators: false) {
                    ZStack(alignment: .topLeading) {
                        treePicture
                            .frame(width: width, height: height)
                        ForEach(placedRooms) { entry in
                            marker(entry.room, spot: entry.spot, s: s)
                        }
                        supports(s: s, front: false)            // starter decks and hanging arms (bare trees)
                        ForEach(placedRooms) { entry in
                            kindOutside(entry, s: s)
                        }
                        supports(s: s, front: true)             // leaves over the joins
                        people(s: s)
                        ForEach(placedRooms) { entry in
                            tapArea(entry.room, spot: entry.spot, s: s)
                            plaque(entry.room)
                                .fixedSize()
                                .position(x: entry.spot.p[0] * s, y: entry.spot.p[1] * s)
                                .onTapGesture { Haptics.light(); Sound.play("sfx_door_open"); onEnter(entry.room) }
                        }
                        ForEach(emptySpots, id: \.self) { key in
                            if let spot = tree.spots[key] { emptySpot(spot, s: s) }
                        }
                        ForEach(placedRooms) { entry in
                            scrollMark(entry, s: s)
                            if let trial, trial.roomID == entry.room.id {
                                trialButtons(entry, kind: trial.kind, s: s)
                                let f = outsideFrame(entry, kind: trial.kind, s: s)
                                Color.clear
                                    .frame(width: f.width, height: f.height)
                                    .position(f.center)
                                    .allowsHitTesting(false)
                                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { onTrialSpot($0) }
                            }
                            if let start = sparkleStart, sparkleRoomID == entry.room.id {
                                SparkleBurst(start: start, radius: 90 * s / 0.38)
                                    .position(outsideFrame(entry, kind: Treehouse.kind(of: entry.room), s: s).center)
                            }
                        }
                    }
                    .frame(width: width, height: height, alignment: .topLeading)
                    .frame(width: geo.size.width, height: height)         // centred: a wider tree overflows both sides
                    .clipped()
                    .animation(.easeOut(duration: 0.25), value: trial?.kind.id)
                    .animation(.easeOut(duration: 0.3), value: placedRooms.map(\.room.space))   // switched in Decorate
            }
            .scrollDisabled(oneScreen)
            // Behind the tree: its own sky colour above and its ground colour below, so pulling the tree past
            // either end shows more sky or more grass, never white (Shannon, 19 Nov).
            .background {
                let edges = TreeEdges.colors(Treehouse.homeTreePicture(for: store.house?.treeBg))
                VStack(spacing: 0) {
                    // above: the picture's top row stretched up, so the trunk and the sky carry on
                    Group {
                        if let strip = edges.strip { Image(uiImage: strip).resizable() } else { edges.top }
                    }
                    .frame(maxHeight: .infinity)
                    edges.bottom.frame(maxHeight: .infinity)
                }
                .ignoresSafeArea()
                .animation(.easeInOut(duration: 0.35), value: store.house?.treeBg)
            }
            .defaultScrollAnchor(.bottom)       // start at the bottom of the tree, like the demo
            // The rooms and the café draw their skies from this (Treehouse.roomPicture).
            .onAppear { Treehouse.currentTreeBg = Treehouse.treeBackground(store.house?.treeBg).id }
            .onChange(of: store.house?.treeBg) { _, id in Treehouse.currentTreeBg = Treehouse.treeBackground(id).id }
            // No bottom bar any more: the tree runs to the bottom of the screen (Shop and Decorate float on it).
            .contentMargins(.bottom, 0, for: .scrollContent)
            .task(id: trial?.roomID ?? focusRoomID) {
                // Bring your deck into view for a space being tried, or while Decorate is open on the tree.
                guard let id = trial?.roomID ?? focusRoomID else { return }
                try? await Task.sleep(nanoseconds: 80_000_000)
                // The plaque a little below the middle: the deck above it stays clear of the Decorate tray.
                withAnimation(.easeInOut(duration: 0.4)) { reader.scrollTo("spot-" + id, anchor: UnitPoint(x: 0.5, y: 0.62)) }
            }
            }
        }
        .ignoresSafeArea(edges: .top)
    }

    /// An invisible box over a room's tap area (laid out with padding, not offset, so its frame is really there):
    /// what the first-steps guide spotlights.
    private func marker(_ room: Room, spot: TreeCatalog.Spot, s: CGFloat) -> some View {
        // The whole deck: its tap area plus the bottom of the deck down past its name plaque (Shannon, 16 Nov: the
        // highlight stopped at "Your deck").
        let tap = rect(spot.r, s)
        let plaque = CGRect(x: CGFloat(spot.p[0]) * s - 80, y: CGFloat(spot.p[1]) * s - 20, width: 160, height: 44)
        let r = tap.union(plaque)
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
        if Treehouse.catalog.home != nil, NodeFactory.image(named: tree.img) != nil {
            // The house's chosen background (Shannon, 19 Nov): the same tree with different scenery; a new choice
            // cross-fades over the old one.
            let name = Treehouse.homeTreePicture(for: store.house?.treeBg)
            ZStack {
                if let home = NodeFactory.image(named: name) ?? NodeFactory.image(named: tree.img) {
                    Image(uiImage: home).resizable()
                        .id(name)
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.35), value: name)
        } else if let decks = NodeFactory.image(named: Treehouse.decksTreePicture) {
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
        let kind = trial?.roomID == entry.room.id ? trial?.kind : Treehouse.kind(of: entry.room)
        if let kind, let image = NodeFactory.image(named: kind.outside) {
            let f = outsideFrame(entry, kind: kind, s: s)
            Image(uiImage: image).resizable()
                .frame(width: f.width, height: f.height)
                .keyframeAnimator(initialValue: CGFloat(1),
                                  trigger: sparkleRoomID == entry.room.id ? sparkleStart : nil) { view, k in
                    view.scaleEffect(x: 2 - k, y: k, anchor: .bottom)          // a hop when it's just been bought
                } keyframes: { _ in
                    KeyframeTrack {
                        CubicKeyframe(1.1, duration: 0.12)
                        CubicKeyframe(0.95, duration: 0.1)
                        SpringKeyframe(1, duration: 0.3, spring: .bouncy)
                    }
                }
                .position(f.center)
                .allowsHitTesting(false)
                .id(kind.id)
                .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .bottom)))
        }
    }

    /// Where a kind's outside stands on a room's deck. The peach pod's numbers are the demo's (440 px wide at 765,
    /// 2068); the cottage and basket nook use their plaque point the same way.
    private func outsideFrame(_ entry: PlacedRoom, kind: Treehouse.Kind?, s: CGFloat) -> (center: CGPoint, width: CGFloat, height: CGFloat) {
        var f = baseFrame(entry.spot, picture: kind?.outside ?? (bareTree && entry.spot.t != nil ? Treehouse.starterDeckPicture : nil),
                          boat: kind?.id == "boat", s: s)
        if let kind, kind.support == .hanging, let h = hangLayout(entry.spot, frame: f, s: s) {
            f.center.y += h.shift                // hangs from where the branch arm really ends
        }
        return f
    }

    /// A picture standing on a player spot: its bottom on the deck's floor line, `o` wide (or 440 x k).
    private func baseFrame(_ spot: TreeCatalog.Spot, picture: String?, boat: Bool = false, s: CGFloat) -> (center: CGPoint, width: CGFloat, height: CGFloat) {
        // A bought space on a bare tree: smaller than the plain deck, standing on its branch (`b`).
        let space = bareTree && picture != nil && picture != Treehouse.starterDeckPicture
        if space {
            let width = CGFloat((spot.o ?? 440 * spot.k) * Treehouse.spaceScale) * s
            let aspect: CGFloat = picture.flatMap { NodeFactory.image(named: $0) }.map { $0.size.height / max($0.size.width, 1) } ?? 1
            let height = width * aspect
            let base = spot.b ?? [spot.p[0] - 8, spot.p[1] - 3]
            return (CGPoint(x: CGFloat(base[0]) * s, y: CGFloat(base[1]) * s - height / 2), width, height)
        }
        let scale = boat ? 1.24 : 1.0          // the boat's rope frame is open: bigger, to hide the room behind
        let width = CGFloat((spot.o ?? 440 * spot.k) * scale) * s
        let aspect: CGFloat = picture.flatMap { NodeFactory.image(named: $0) }.map { $0.size.height / max($0.size.width, 1) } ?? 1
        let height = width * aspect
        let bottom = CGFloat(spot.p[1] - 3 + (boat ? 18 : 0)) * s
        return (CGPoint(x: CGFloat(spot.p[0] - 8) * s, y: bottom - height / 2), width, height)
    }

    // MARK: Supports (trees with bare branches)
    //
    // Shannon, 17 Nov (ChatGPT's "swappable supports"): the tree owns the branch, the player owns everything attached
    // to it. Each player spot shows what its space needs: nothing bought yet → the plain starter deck; a deck or log
    // space → its own picture (which includes its deck or log); a hanging space → a branch arm from the branch tip,
    // with the space hanging from its end. A leaf cluster covers each join.

    private var bareTree: Bool { tree.bare == true }

    /// The player spots of this tree, with whoever lives there (nil: nobody yet).
    private var playerSpots: [(key: String, spot: TreeCatalog.Spot, entry: PlacedRoom?)] {
        Treehouse.catalog.rooms.filter { !$0.shared }.compactMap { info in
            guard let spot = tree.spots[info.id], spot.t != nil else { return nil }
            return (info.id, spot, placedRooms.first { $0.key == info.id })
        }
    }

    private func shownKind(_ entry: PlacedRoom?) -> Treehouse.Kind? {
        guard let entry else { return nil }
        return trial?.roomID == entry.room.id ? trial?.kind : Treehouse.kind(of: entry.room)
    }

    /// The branch arm for a hanging space: it grows out of the trunk (`t`) and ends just above the space's rope, so
    /// the space hangs at exactly the height its deck would stand. Mirrored when the space is left of the trunk.
    private func hangLayout(_ spot: TreeCatalog.Spot, frame f: (center: CGPoint, width: CGFloat, height: CGFloat), s: CGFloat)
        -> (arm: CGRect, mirrored: Bool, start: CGPoint, shift: CGFloat)? {
        guard bareTree, let t = spot.t, let arm = NodeFactory.image(named: Treehouse.hangArmPicture) else { return nil }
        let trunk = CGFloat(t) * s                                   // s: screen points per tree pixel
        let rope = CGPoint(x: f.center.x, y: f.center.y - f.height / 2 + f.height * 0.01)
        let a = Treehouse.hangArm
        let mirrored = rope.x < trunk
        let scale = abs(rope.x - trunk) / max(abs(a.hook.x - a.start.x) * arm.size.width, 1)
        let w = arm.size.width * scale, h = arm.size.height * scale
        let hookX = mirrored ? (1 - a.hook.x) * w : a.hook.x * w
        let origin = CGPoint(x: rope.x - hookX, y: rope.y - a.hook.y * h)
        let startX = mirrored ? (1 - a.start.x) * w : a.start.x * w
        return (CGRect(origin: origin, size: CGSize(width: w, height: h)), mirrored,
                CGPoint(x: origin.x + startX, y: origin.y + a.start.y * h), 0)
    }

    /// Behind the spaces: starter decks and hanging arms. In front (`front`): a leaf cluster over each arm's join.
    @ViewBuilder
    private func supports(s: CGFloat, front: Bool) -> some View {
        if bareTree {
            ForEach(playerSpots, id: \.key) { item in
                let kind = shownKind(item.entry)
                if kind == nil {
                    if !front, let deck = NodeFactory.image(named: Treehouse.starterDeckPicture) {
                        let f = baseFrame(item.spot, picture: Treehouse.starterDeckPicture, s: s)
                        Image(uiImage: deck).resizable()
                            .frame(width: f.width, height: f.height)
                            .position(f.center)
                            .allowsHitTesting(false)
                            .transition(.opacity)
                    }
                } else if let kind, kind.support == .hanging, let arm = NodeFactory.image(named: Treehouse.hangArmPicture),
                          let h = hangLayout(item.spot, frame: baseFrame(item.spot, picture: kind.outside, boat: kind.id == "boat", s: s), s: s) {
                    if front {
                        if let leaves = NodeFactory.image(named: Treehouse.joinLeavesPicture) {
                            let w = max(h.arm.height * 0.62, 26)
                            Image(uiImage: leaves).resizable()
                                .frame(width: w, height: w * leaves.size.height / max(leaves.size.width, 1))
                                .position(h.start)
                                .allowsHitTesting(false)
                        }
                    } else {
                        Image(uiImage: arm).resizable()
                            .frame(width: h.arm.width, height: h.arm.height)
                            .scaleEffect(x: h.mirrored ? -1 : 1, y: 1)
                            .position(x: h.arm.midX, y: h.arm.midY)
                            .allowsHitTesting(false)
                            .transition(.opacity)
                    }
                }
            }
        }
    }

    /// An invisible point at a room's spot, for scrolling it into view.
    /// It sits at the room's name plaque. (A spacer above it, not padding: with the id on a padded view, scrolling
    /// to it went to the top of the tree.)
    private func scrollMark(_ entry: PlacedRoom, s: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(width: 1, height: max(CGFloat(entry.spot.p[1]) * s, 0))
            Color.clear.frame(width: 1, height: 1)
                .id("spot-" + entry.room.id)
        }
        .padding(.leading, CGFloat(entry.spot.p[0]) * s)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// ✕ and ✓ above a space being tried, the same pair and size as for furniture in a room.
    private func trialButtons(_ entry: PlacedRoom, kind: Treehouse.Kind, s: CGFloat) -> some View {
        let f = outsideFrame(entry, kind: kind, s: s)
        let owned = store.owns(kind)
        return HStack(spacing: 10) {
            Button(action: onCancelTrial) {
                ArtButtonImage(name: "ui_cancel", size: 50, fallback: "xmark", color: "#D9503A")
            }
            .buttonStyle(PressStyleButton())
            .accessibilityLabel("Don't buy it")
            Button(action: onConfirmTrial) {
                ArtButtonImage(name: "ui_ok", size: 50, fallback: "checkmark", color: "#5E9E48")
            }
            .buttonStyle(PressStyleButton())
            .accessibilityLabel(owned ? "Use the \(kind.name)" : "Buy the \(kind.name) for \(kind.price) coins")
        }
        .shadow(color: Color(hex: "#3B3D40").opacity(0.18), radius: 0, y: 2)
        .position(x: f.center.x, y: max(trialButtonsY(entry, kind: kind, frame: f, s: s), 40))
        .transition(.opacity)
    }

    /// Where ✕ and ✓ go: just above the space; above its rope ring and branch arm if it hangs, so they don't hide
    /// what it hangs from (Shannon, 17 Nov: the lantern's rope seemed to go nowhere).
    private func trialButtonsY(_ entry: PlacedRoom, kind: Treehouse.Kind, frame f: (center: CGPoint, width: CGFloat, height: CGFloat),
                               s: CGFloat) -> CGFloat {
        let top = f.center.y - f.height / 2
        guard kind.support == .hanging, let h = hangLayout(entry.spot, frame: f, s: s) else { return top - 8 }
        return min(top, h.arm.minY) - 30
    }

    private func tapArea(_ room: Room, spot: TreeCatalog.Spot, s: CGFloat) -> some View {
        let r = rect(spot.r, s)
        return Button { Haptics.light(); Sound.play("sfx_door_open"); onEnter(room) } label: {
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
        .overlay(alignment: .topTrailing) {
            // Gifts from friends waiting in your gift nook (Shannon, 17 Nov).
            let waiting = room.kind == .bedroom && room.ownerID == store.uid ? store.giftsWaiting.count : 0
            if waiting > 0 {
                Text("\(waiting)")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 5)
                    .frame(minWidth: 21, minHeight: 21)
                    .background(Capsule().fill(Color(hex: "#E0563B")))
                    .overlay(Capsule().strokeBorder(Color(hex: "#FFF8EC"), lineWidth: 2))
                    .fixedSize()
                    .offset(x: 8, y: -9)
                    .accessibilityLabel("\(waiting) \(waiting == 1 ? "gift" : "gifts") waiting")
            }
        }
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
                let points = standPoints(key: key, spot: spot, s: s)
                ForEach(Array((byKey[key] ?? []).prefix(points.count).enumerated()), id: \.element) { pair in
                    character(pair.element, at: points[pair.offset], k: spot.k, s: s)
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

    /// Where people stand at a spot, in tree pixels. On a bare tree's player spots: on whatever is there now (the
    /// starter deck or the space's picture), at its door or just behind its front railing. Elsewhere: the spot's own
    /// standing places from the catalog.
    private func standPoints(key: String, spot: TreeCatalog.Spot, s: CGFloat) -> [[Double]] {
        guard bareTree, spot.t != nil, s > 0 else { return spot.s }
        let entry = placedRooms.first { $0.key == key }
        let kind = shownKind(entry)
        let f = entry.map { outsideFrame($0, kind: kind, s: s) }
            ?? baseFrame(spot, picture: Treehouse.starterDeckPicture, s: s)
        let picked = kind.map(\.stand) ?? Treehouse.starterDeckStand
        return picked.map { p in
            [Double((f.center.x - f.width / 2 + p.x * f.width) / s), Double((f.center.y - f.height / 2 + p.y * f.height) / s)]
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

/// The edges of a tree picture, worked out once per picture, for the backdrop behind the tree so an overscroll never
/// shows white (Shannon, 19 Nov): its top row (median of the top rows, smoothed sideways so a star or cloud speck
/// doesn't become a streak) to stretch upward, and the average colour of its top and bottom rows.
enum TreeEdges {
    typealias Edges = (top: Color, bottom: Color, strip: UIImage?)
    private static var cache: [String: Edges] = [:]

    static func colors(_ name: String) -> Edges {
        if let hit = cache[name] { return hit }
        let fallback: Edges = (top: Color(hex: "#91D9EE"), bottom: Color(hex: "#B5C85E"), strip: nil)
        guard let cg = NodeFactory.image(named: name)?.cgImage, cg.height > 16,
              let top = pixels(cg, y: 0, rows: 8), let bottom = pixels(cg, y: cg.height - 8, rows: 8) else { return fallback }
        let result: Edges = (top: average(top), bottom: average(bottom), strip: strip(top, width: cg.width))
        cache[name] = result
        return result
    }

    /// RGBA bytes of `rows` rows starting at `y`.
    private static func pixels(_ cg: CGImage, y: Int, rows: Int) -> [UInt8]? {
        guard let part = cg.cropping(to: CGRect(x: 0, y: y, width: cg.width, height: rows)) else { return nil }
        let w = part.width, h = part.height
        var px = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(part, in: CGRect(x: 0, y: 0, width: w, height: h))
        return px
    }

    private static func average(_ px: [UInt8]) -> Color {
        var r = 0, g = 0, b = 0
        for i in stride(from: 0, to: px.count, by: 4) { r += Int(px[i]); g += Int(px[i + 1]); b += Int(px[i + 2]) }
        let n = Double(px.count / 4) * 255
        return Color(red: Double(r) / n, green: Double(g) / n, blue: Double(b) / n)
    }

    /// One row: per column the median of the rows, then a sideways median over 11 columns.
    private static func strip(_ px: [UInt8], width w: Int) -> UIImage? {
        let rows = px.count / 4 / w
        var row = [UInt8](repeating: 255, count: w * 4)
        for x in 0..<w {
            for c in 0..<3 {
                let v = (0..<rows).map { px[($0 * w + x) * 4 + c] }.sorted()
                row[x * 4 + c] = v[v.count / 2]
            }
        }
        var out = row
        for x in 0..<w {
            for c in 0..<3 {
                let v = (max(0, x - 5)...min(w - 1, x + 5)).map { row[$0 * 4 + c] }.sorted()
                out[x * 4 + c] = v[v.count / 2]
            }
        }
        guard let provider = CGDataProvider(data: Data(out) as CFData),
              let img = CGImage(width: w, height: 1, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                                space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                                provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { return nil }
        return UIImage(cgImage: img)
    }
}
