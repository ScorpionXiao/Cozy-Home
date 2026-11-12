import SwiftUI
import SpriteKit

/// The whole house as a dollhouse cut-away: shared rooms on the ground floor,
/// bedrooms on the floors above (2 per floor). More players = more floors.
/// Each room is drawn with its own vanishing point (a mini version of the room view).
/// Tap a room to go inside.
struct HouseOverviewView: View {
    @EnvironmentObject var store: HouseStore
    var onEnter: (Room) -> Void
    var onInvite: () -> Void

    private let roomsPerFloor = 2

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                roof
                VStack(spacing: 8) {
                    // Top floor first, so the first players' bedrooms sit right above the living room.
                    ForEach(Array(bedroomFloors.enumerated().reversed()), id: \.offset) { pair in
                        HStack(alignment: .bottom, spacing: 8) {
                            ForEach(pair.element, id: \.self) { slot in
                                slotView(slot)
                            }
                            if pair.element.count < roomsPerFloor {
                                Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                            }
                        }
                        floorBeam
                    }
                    HStack(alignment: .bottom, spacing: 8) {
                        ForEach(sharedRooms) { room in
                            roomButton(room)
                        }
                        if sharedRooms.count % roomsPerFloor != 0 {
                            Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                        }
                    }
                }
                .padding(10)
                .background(Color(uiColor: SKColor(hex: "#9C6B4E")))
                ground
            }
            .frame(maxWidth: 720)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: Layout data

    /// A bedroom, or an empty slot waiting for a player.
    private enum Slot: Hashable {
        case room(String)
        case empty(Int)
    }

    private var sharedRooms: [Room] { store.rooms.filter { $0.kind == .shared } }

    private var bedroomFloors: [[Slot]] {
        let bedrooms = store.rooms.filter { $0.kind == .bedroom }.map { Slot.room($0.id) }
        let emptyCount = max((store.house?.maxPlayers ?? 0) - bedrooms.count, 0)
        let slots = bedrooms + (0..<emptyCount).map { Slot.empty($0) }
        return stride(from: 0, to: slots.count, by: roomsPerFloor).map {
            Array(slots[$0..<min($0 + roomsPerFloor, slots.count)])
        }
    }

    // MARK: Pieces

    @ViewBuilder
    private func slotView(_ slot: Slot) -> some View {
        switch slot {
        case .room(let id):
            if let room = store.rooms.first(where: { $0.id == id }) {
                roomButton(room)
            }
        case .empty:
            Button(action: onInvite) {
                VStack(spacing: 6) {
                    Image(systemName: "person.badge.plus").font(.title2)
                    Text("Empty bedroom").font(.caption.bold())
                    Text("Invite a player").font(.caption2)
                }
                .foregroundStyle(.white.opacity(0.9))
                .frame(maxWidth: .infinity)
                .aspectRatio(stageAspect(GameConfig.bedroomGrid), contentMode: .fit)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.black.opacity(0.25)))
                .overlay(RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [5])).foregroundStyle(.white.opacity(0.6)))
            }
            .buttonStyle(.plain)
        }
    }

    private func roomButton(_ room: Room) -> some View {
        let visitors = store.visitors(in: room.id)
        return Button { onEnter(room) } label: {
            RoomThumbnail(room: room, items: store.items(in: room.id), visitors: visitors.map(\.id))
                .aspectRatio(stageAspect(room.grid), contentMode: .fit)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(alignment: .topLeading) {
                    HStack(spacing: 4) {
                        Image(systemName: room.kind == .shared ? "sofa.fill" : (store.canEdit(room) ? "bed.double.fill" : "lock.fill"))
                        Text(store.displayName(of: room))
                        ForEach(visitors) { v in
                            Text(String(v.name.prefix(1)).uppercased())
                                .font(.caption2.bold())
                                .frame(width: 16, height: 16)
                                .background(Circle().fill(Color(uiColor: NodeFactory.avatarColor(for: v.id))))
                        }
                    }
                    .font(.caption.bold())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(Capsule().fill(Color.black.opacity(0.45)))
                    .padding(6)
                }
        }
        .buttonStyle(.plain)
    }

    private var roof: some View {
        ZStack {
            RoofShape().fill(Color(uiColor: SKColor(hex: "#B5513A")))
            VStack(spacing: 2) {
                Text(store.house?.name ?? "").font(.headline).foregroundStyle(.white)
                Text("\(store.house?.members.count ?? 0)/\(store.house?.maxPlayers ?? 0) players")
                    .font(.caption).foregroundStyle(.white.opacity(0.85))
            }
            .padding(.top, 30)
        }
        .frame(height: 110)
        .padding(.horizontal, -12)
    }

    private var floorBeam: some View {
        Rectangle().fill(Color(uiColor: SKColor(hex: "#7A4E36"))).frame(height: 6).padding(.horizontal, -10)
    }

    private var ground: some View {
        Rectangle().fill(Color(uiColor: SKColor(hex: "#8DB67A"))).frame(height: 18).padding(.horizontal, -24)
    }

    private func stageAspect(_ grid: GridSize) -> CGFloat {
        let b = StageProjection(grid: grid, cell: GameConfig.cellSize).bounds
        return b.width / max(b.height, 1)
    }
}

struct RoofShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

/// A small picture of a room using the same stage camera as the real room,
/// so the overview always matches what you see inside (art included, once it exists).
struct RoomThumbnail: View {
    let room: Room
    let items: [PlacedItem]
    let visitors: [String]

    var body: some View {
        Canvas { ctx, size in
            let proj = StageProjection(grid: room.grid, cell: GameConfig.cellSize, loftRows: room.loftRows, wallRows: room.wallRows)
            let b = proj.bounds
            let s = min(size.width / b.width, size.height / b.height)
            let ox = (size.width - b.width * s) / 2, oy = (size.height - b.height * s) / 2
            func t(_ p: CGPoint) -> CGPoint {          // stage coords (y up) -> canvas (y down)
                CGPoint(x: ox + (p.x - b.minX) * s, y: size.height - oy - (p.y - b.minY) * s)
            }
            func fill(_ pts: [CGPoint], _ hex: String, darker: CGFloat = 0, lighter: CGFloat = 0) {
                var path = Path()
                path.addLines(pts.map(t))
                path.closeSubpath()
                var color = SKColor(hex: hex)
                if darker > 0 { color = color.darker(darker) }
                if lighter > 0 { color = color.lighter(lighter) }
                ctx.fill(path, with: .color(Color(uiColor: color)))
            }
            func rect(from pts: [CGPoint]) -> CGRect {
                let c = pts.map(t)
                let xs = c.map(\.x), ys = c.map(\.y)
                return CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
            }

            // Room shell
            let theme = RoomThemes.theme(room.theme)
            if let bg = NodeFactory.image(named: theme.backgroundImage) {
                ctx.draw(Image(uiImage: bg), in: rect(from: [CGPoint(x: b.minX, y: b.minY), CGPoint(x: b.maxX, y: b.maxY)]))
            } else {
                fill(proj.ceilingQuad, theme.wallColor, lighter: 0.45)
                fill(proj.backWall, theme.wallColor)
                fill(proj.leftWall, theme.wallColor, darker: 0.1)
                fill(proj.rightWall, theme.wallColor, darker: 0.1)
                fill(proj.floorQuad, theme.floorColor)
            }

            // Wall items (always behind furniture)
            for item in items where item.surface.isWall {
                let q = proj.wallQuad(item.surface, col: CGFloat(item.col), row: CGFloat(item.row),
                                      cols: CGFloat(item.footprint.cols), rows: CGFloat(item.footprint.rows))
                if item.surface == .back, let art = NodeFactory.image(named: item.definition.assetName) {
                    ctx.draw(Image(uiImage: art), in: rect(from: q))
                } else {
                    fill(q, item.definition.placeholderColor)
                }
            }

            func drawItem(_ item: PlacedItem) {
                let def = item.definition
                let base = proj.baseHeight(of: item.surface)
                let l = CGFloat(item.col), z0 = CGFloat(item.row)
                let w = CGFloat(item.footprint.cols), z1 = z0 + CGFloat(item.footprint.rows)
                if let art = NodeFactory.image(named: def.assetName) {
                    if def.layer == .rug {
                        ctx.draw(Image(uiImage: art), in: rect(from: proj.quad(col: l, row: z0, cols: w, rows: z1 - z0, height: base)))
                    } else {
                        let width = w * proj.cell * proj.scale(atRow: z1)
                        let height = width * art.size.height / max(art.size.width, 1)
                        let foot = proj.point(col: l + w / 2, row: z1, height: base)
                        ctx.draw(Image(uiImage: art), in: rect(from: [CGPoint(x: foot.x - width / 2, y: foot.y),
                                                                      CGPoint(x: foot.x + width / 2, y: foot.y + height)]))
                    }
                } else {
                    let h = max(def.height, 0.03)
                    fill(proj.quad(col: l, row: z0, cols: w, rows: z1 - z0, height: base + h), def.placeholderColor, lighter: 0.18)
                    fill([proj.point(col: l, row: z1, height: base), proj.point(col: l + w, row: z1, height: base),
                          proj.point(col: l + w, row: z1, height: base + h), proj.point(col: l, row: z1, height: base + h)],
                         def.placeholderColor)
                }
            }
            let byDepth: (PlacedItem, PlacedItem) -> Bool = { ($0.row + $0.footprint.rows) < ($1.row + $1.footprint.rows) }
            let floorItems = items.filter { $0.surface == .floor }.sorted(by: byDepth)
            let loftItems = items.filter { $0.surface == .loft }.sorted(by: byDepth)

            // Under the loft, then the loft with its items and railing, then the stairs, then the front.
            for item in floorItems where item.row + item.footprint.rows <= room.loftRows { drawItem(item) }
            if room.loftRows > 0 {
                fill(proj.loftTop, theme.woodColor, lighter: 0.22)
                fill(proj.loftFront, theme.woodColor)
                for item in loftItems { drawItem(item) }
                let lr = CGFloat(room.loftRows), h1 = proj.loftHeight + GameConfig.stageRailingHeight
                fill([proj.point(col: 0, row: lr, height: h1 - 0.1), proj.point(col: CGFloat(room.grid.cols), row: lr, height: h1 - 0.1),
                      proj.point(col: CGFloat(room.grid.cols), row: lr, height: h1 + 0.1), proj.point(col: 0, row: lr, height: h1 + 0.1)],
                     theme.woodColor)
                let w = CGFloat(GameConfig.stairsWidth), front = CGFloat(room.grid.rows)
                fill([proj.point(col: w, row: front), proj.point(col: w, row: lr, height: proj.loftHeight - 0.35),
                      proj.point(col: w, row: lr, height: proj.loftHeight), proj.point(col: w, row: front, height: 0.35)],
                     theme.woodColor, darker: 0.15)
            }
            for item in floorItems where item.row + item.footprint.rows > room.loftRows { drawItem(item) }

            // Players inside: little figures spread along the front.
            for (i, id) in visitors.enumerated() {
                let col = CGFloat(room.grid.cols) * CGFloat(i + 1) / CGFloat(visitors.count + 1)
                let foot = t(proj.point(col: col, row: CGFloat(room.grid.rows) - 0.6))
                let r = proj.cell * 0.28 * s
                let body = CGRect(x: foot.x - r, y: foot.y - r * 3, width: r * 2, height: r * 3)
                ctx.fill(Path(roundedRect: body, cornerRadius: r), with: .color(Color(uiColor: NodeFactory.avatarColor(for: id))))
                ctx.fill(Path(ellipseIn: CGRect(x: foot.x - r * 0.8, y: body.minY - r * 1.5, width: r * 1.6, height: r * 1.6)),
                         with: .color(Color(uiColor: SKColor(hex: "#F3D9C4"))))
            }
        }
    }
}
