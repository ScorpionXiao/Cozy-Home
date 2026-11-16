import SwiftUI
import UIKit

/// House settings (the people button on the tree): the house code to share, who lives here, who may decorate which
/// room, your character and nickname, and renaming, deleting or leaving the house.
///
/// Drawn like the rest of the game (Shannon, 15 Nov: it looked like iOS Settings, the most different screen): warm
/// paper, cards with brown outlines and a soft drop, the Store's wooden title tab, chunky rounded buttons.
struct HouseSettingsView: View {
    @EnvironmentObject var store: HouseStore
    @Environment(\.dismiss) private var dismiss
    @State private var nickname = ""
    @State private var houseName = ""
    @State private var confirmDelete = false
    @State private var copied = false

    private let ink = Color(hex: "#4A2F1C")
    private let soft = Color(hex: "#8A6240")
    private let wood = Color(hex: "#5A3D29")
    private let paper = Color(hex: "#FBF4E9")
    private let card = Color(hex: "#FFF8EC")
    private let accent = Color(hex: "#E9763D")
    private let leaf = Color(hex: "#7FA36B")

    var body: some View {
        ZStack(alignment: .topTrailing) {
            paper.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                if let house = store.house {
                    VStack(alignment: .leading, spacing: 16) {
                        titleTab(house)
                        codeCard(house)
                        playersCard(house)
                        decorateCard(house)
                        meCard
                        if store.isOwner { ownerCard } else { leaveCard }
                    }
                    .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 40)
                }
            }
            closeButton.padding(.trailing, 14).padding(.top, 14)
        }
        .foregroundStyle(ink)
        .presentationDragIndicator(.visible)
        .onAppear {
            nickname = store.myName
            houseName = store.house?.name ?? ""
        }
        .confirmationDialog("Delete \(store.house?.name ?? "this house") for everyone?",
                            isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete house", role: .destructive) {
                dismiss()
                Task { await store.deleteHouse() }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    // MARK: Pieces

    private func titleTab(_ house: House) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(house.name)
                .font(.system(size: 26, weight: .heavy, design: .rounded))
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(store.isOwner ? "YOUR TREEHOUSE" : "OUR TREEHOUSE")
                .font(.system(size: 11, weight: .heavy, design: .rounded)).kerning(1)
                .foregroundStyle(soft)
        }
        .padding(.horizontal, 18).padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color(hex: "#F6E7C8")))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(wood, lineWidth: 2.5))
        .shadow(color: wood.opacity(0.25), radius: 0, y: 3)
        .padding(.trailing, 60)         // clear of the ✕
    }

    private var closeButton: some View {
        Button { dismiss() } label: {
            Image(systemName: "xmark")
                .font(.system(size: 15, weight: .heavy))
                .foregroundStyle(ink)
                .frame(width: 40, height: 40)
                .background(Circle().fill(Color(hex: "#E8BE90")))
                .overlay(Circle().strokeBorder(wood, lineWidth: 2.5))
                .shadow(color: wood.opacity(0.35), radius: 0, y: 3)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Close")
    }

    private func cardBox<Content: View>(_ title: String? = nil, note: String? = nil,
                                        @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title {
                Text(title).font(.system(size: 17, weight: .heavy, design: .rounded))
            }
            content()
            if let note {
                Text(note)
                    .font(.system(size: 12.5, weight: .bold, design: .rounded))
                    .foregroundStyle(soft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22).fill(card).shadow(color: wood.opacity(0.22), radius: 0, y: 4))
        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(wood, lineWidth: 2.5))
    }

    private func chunkyButton(_ title: String, icon: String? = nil, filled: Bool = true, danger: Bool = false,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) { chunkyLabel(title, icon: icon, filled: filled, danger: danger) }
            .buttonStyle(.plain)
    }

    private func chunkyLabel(_ title: String, icon: String? = nil, filled: Bool = true, danger: Bool = false) -> some View {
        HStack(spacing: 7) {
            if let icon { Image(systemName: icon).font(.system(size: 14, weight: .heavy)) }
            Text(title).font(.system(size: 15.5, weight: .heavy, design: .rounded))
        }
        .foregroundStyle(filled ? .white : (danger ? Color(hex: "#B5432A") : ink))
        .frame(maxWidth: .infinity).frame(height: 46)
        .background(RoundedRectangle(cornerRadius: 16)
            .fill(filled ? (danger ? Color(hex: "#D9503A") : accent) : Color(hex: "#FFFDF7"))
            .shadow(color: wood, radius: 0, y: 3))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(danger && !filled ? Color(hex: "#B5432A") : wood, lineWidth: 2))
    }

    private func field(_ placeholder: String, text: Binding<String>, onSave: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            TextField("", text: text, prompt: Text(placeholder).foregroundColor(Color(hex: "#C9AE8A")))
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .submitLabel(.done)
                .onSubmit(onSave)
                .padding(.horizontal, 12).frame(height: 44)
                .background(RoundedRectangle(cornerRadius: 14).fill(Color(hex: "#FFFDF7")))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color(hex: "#D9C4A3"), lineWidth: 2))
            Button(action: onSave) {
                Text("Save")
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16).frame(height: 44)
                    .background(RoundedRectangle(cornerRadius: 14).fill(leaf).shadow(color: wood, radius: 0, y: 3))
                    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(wood, lineWidth: 2))
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: Cards

    private func codeCard(_ house: House) -> some View {
        cardBox("Invite a friend",
                note: "On their phone: Enter → Join a friend → type this code. A new room grows on the tree for them.") {
            HStack(spacing: 8) {
                ForEach(Array(house.id.enumerated()), id: \.offset) { pair in
                    Text(String(pair.element))
                        .font(.system(size: 30, weight: .black, design: .rounded))
                        .frame(maxWidth: .infinity).frame(height: 62)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Color(hex: "#FBEFD0")))
                        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color(hex: "#E3D3B5"), lineWidth: 2))
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("House code \(house.id.map(String.init).joined(separator: " "))")
            HStack(spacing: 10) {
                chunkyButton(copied ? "Copied!" : "Copy code", icon: copied ? "checkmark" : "doc.on.doc") {
                    UIPasteboard.general.string = house.id
                    copied = true
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 1_600_000_000)
                        copied = false
                    }
                }
                ShareLink(item: "Come live in my treehouse in Cosy Home! House code: \(house.id)") {
                    chunkyLabel("Send", icon: "square.and.arrow.up", filled: false)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func playersCard(_ house: House) -> some View {
        cardBox("Who lives here · \(house.members.count) of \(house.maxPlayers)") {
            VStack(spacing: 8) {
                ForEach(house.members, id: \.self) { member in
                    HStack(spacing: 10) {
                        AvatarFace(look: store.displayLook(of: member), size: 38)
                            .overlay(Circle().strokeBorder(wood, lineWidth: 2))
                            .overlay(alignment: .bottomTrailing) {
                                Circle().fill(isOnline(member) ? leaf : Color(hex: "#CDBFAE"))
                                    .frame(width: 11, height: 11)
                                    .overlay(Circle().strokeBorder(card, lineWidth: 2))
                            }
                        VStack(alignment: .leading, spacing: 1) {
                            Text(member == store.uid ? "\(house.name(of: member)) (you)" : house.name(of: member))
                                .font(.system(size: 15.5, weight: .heavy, design: .rounded))
                            if let line = whereIs(member) {
                                Text(line).font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(soft)
                            }
                        }
                        Spacer(minLength: 4)
                        if member == house.ownerID { chip("Owner") }
                    }
                    .padding(.horizontal, 10).padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 14).fill(Color(hex: "#FFF1E2")))
                }
                if store.isOwner {
                    HStack {
                        Text("Room for").font(.system(size: 15, weight: .heavy, design: .rounded))
                        Spacer()
                        stepButton("minus", enabled: house.maxPlayers > max(1, house.members.count)) {
                            store.setMaxPlayers(house.maxPlayers - 1)
                        }
                        Text("\(house.maxPlayers)")
                            .font(.system(size: 18, weight: .black, design: .rounded))
                            .frame(minWidth: 30)
                        stepButton("plus", enabled: house.maxPlayers < GameConfig.maxPlayersLimit) {
                            store.setMaxPlayers(house.maxPlayers + 1)
                        }
                        Text("players").font(.system(size: 15, weight: .heavy, design: .rounded))
                    }
                    .padding(.top, 4)
                }
            }
        }
    }

    private func chip(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11.5, weight: .heavy, design: .rounded))
            .foregroundStyle(.white)
            .padding(.horizontal, 9).padding(.vertical, 3)
            .background(Capsule().fill(Color(hex: "#D9A834")))
            .overlay(Capsule().strokeBorder(wood, lineWidth: 1.5))
    }

    private func stepButton(_ icon: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .black))
                .foregroundStyle(ink)
                .frame(width: 34, height: 34)
                .background(Circle().fill(Color(hex: "#F6E7C8")))
                .overlay(Circle().strokeBorder(wood, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
        .accessibilityLabel(icon == "plus" ? "One more spot" : "One less spot")
    }

    /// Who may decorate: your room (you decide) and, for the house owner, the shared rooms.
    @ViewBuilder
    private func decorateCard(_ house: House) -> some View {
        let rooms = store.rooms.filter { store.canManagePermissions(of: $0) }
        let anyone = house.members.contains { $0 != store.uid }
        if !rooms.isEmpty {
            cardBox("Who can decorate",
                    note: anyone
                        ? "Your room is only yours unless you switch a friend on. Shared spaces are for everyone unless you switch someone off."
                        : "Once friends move in, choose here who can decorate your room and the shared spaces.") {
                if anyone {
                    VStack(spacing: 10) {
                        ForEach(rooms) { room in permissionRow(room, house: house) }
                    }
                }
            }
        }
    }

    private func permissionRow(_ room: Room, house: House) -> some View {
        let others = house.members.filter { $0 != store.uid && $0 != room.ownerID && !(room.kind == .shared && $0 == house.ownerID) }
        return VStack(alignment: .leading, spacing: 6) {
            Text(store.displayName(of: room)).font(.system(size: 14, weight: .heavy, design: .rounded)).foregroundStyle(soft)
            ForEach(others, id: \.self) { member in
                Toggle(isOn: Binding(get: { store.canEdit(room, player: member) },
                                     set: { store.setPermission($0, for: member, in: room) })) {
                    HStack(spacing: 8) {
                        AvatarFace(look: store.displayLook(of: member), size: 26)
                        Text(house.name(of: member)).font(.system(size: 15, weight: .bold, design: .rounded))
                    }
                }
                .tint(leaf)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color(hex: "#FFF1E2")))
    }

    /// Your character and name. (Changing your character moved here from "My treehouses", which is off for the first
    /// launch: GameConfig.multipleTrees.)
    private var meCard: some View {
        cardBox("You") {
            HStack(spacing: 12) {
                AvatarFace(look: store.myLook, size: 46)
                Button {
                    dismiss()
                    store.editingCharacter = true
                } label: {
                    chunkyLabel("Change my character", icon: "tshirt", filled: false)
                }
                .buttonStyle(.plain)
            }
            field("Nickname", text: $nickname) { store.setNickname(nickname) }
        }
    }

    private var ownerCard: some View {
        cardBox("Treehouse name",
                note: "Deleting removes the treehouse, every room and all furniture, for everyone. It can't be undone.") {
            field("Treehouse name", text: $houseName) { store.renameHouse(houseName) }
            chunkyButton("Delete this treehouse", icon: "trash", filled: false, danger: true) { confirmDelete = true }
                .disabled(store.busy)
                .padding(.top, 4)
        }
    }

    private var leaveCard: some View {
        cardBox(note: "Your room stays on the tree, so it's all still there if you come back.") {
            chunkyButton("Move out of this treehouse", icon: "door.left.hand.open", filled: false, danger: true) {
                dismiss()
                Task { await store.leaveHouse() }
            }
        }
    }

    // MARK: Helpers

    private func isOnline(_ uid: String) -> Bool {
        uid == store.uid || (store.presence[uid]?.isOnline ?? false)
    }

    private func whereIs(_ uid: String) -> String? {
        if uid == store.uid {
            return store.currentRoom.map { "in \(store.displayName(of: $0))" } ?? "on the tree"
        }
        guard let p = store.presence[uid], p.isOnline else { return "away" }
        guard let room = store.rooms.first(where: { $0.id == p.roomID }) else { return "on the tree" }
        return "in \(store.displayName(of: room))"
    }
}
