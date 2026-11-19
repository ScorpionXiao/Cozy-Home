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
    @State private var bgRow: CGRect = .zero          // the background row's content, in its scroll view
    @State private var bgViewport: CGFloat = 1        // the background row's visible width
    // Sound and vibration (the teammate's feedback branch, merged 15 Nov): stored on the phone.
    @AppStorage(Haptics.settingKey) private var hapticsOn = true
    @AppStorage(Sound.musicKey) private var musicOn = true
    @AppStorage(Sound.effectsKey) private var effectsOn = true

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
                        backgroundCard(house)       // right under the code, so it shows without scrolling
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
        // The drop shadow sits under the tab only (on the whole view it doubled the letters).
        .background(RoundedRectangle(cornerRadius: 14).fill(Color(hex: "#F6E7C8"))
            .shadow(color: wood.opacity(0.25), radius: 0, y: 3))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(wood, lineWidth: 2.5))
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
                .onSubmit { Haptics.light(); Sound.play("ui_save"); onSave() }
                .padding(.horizontal, 12).frame(height: 44)
                .background(RoundedRectangle(cornerRadius: 14).fill(Color(hex: "#FFFDF7")))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color(hex: "#D9C4A3"), lineWidth: 2))
            Button { Haptics.light(); Sound.play("ui_save"); onSave() } label: {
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

    /// The house code to share: compact (Shannon, 19 Nov), one row with the code and small Copy and Send
    /// buttons, so the Background card below it shows without scrolling.
    private func codeCard(_ house: House) -> some View {
        cardBox("Invite a friend") {
            HStack(spacing: 6) {
                HStack(spacing: 6) {
                    ForEach(Array(house.id.enumerated()), id: \.offset) { pair in
                        Text(String(pair.element))
                            .font(.system(size: 22, weight: .black, design: .rounded))
                            .frame(maxWidth: .infinity).frame(height: 44)
                            .background(RoundedRectangle(cornerRadius: 11).fill(Color(hex: "#FBEFD0")))
                            .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(Color(hex: "#E3D3B5"), lineWidth: 2))
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("House code \(house.id.map(String.init).joined(separator: " "))")
                Button {
                    UIPasteboard.general.string = house.id
                    Haptics.light()
                    Sound.play("ui_copy")
                    copied = true
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 1_600_000_000)
                        copied = false
                    }
                } label: {
                    iconTile(copied ? "checkmark" : "doc.on.doc", filled: true)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(copied ? "Copied" : "Copy code")
                ShareLink(item: "Come live in my treehouse in Cosy Home! House code: \(house.id)") {
                    iconTile("square.and.arrow.up", filled: false)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Send code")
            }
            .padding(.bottom, 3)                        // room for the buttons' wooden shadow
        }
    }

    /// A small square button in the chunky style (Copy and Send on the invite card).
    private func iconTile(_ icon: String, filled: Bool) -> some View {
        Image(systemName: icon)
            .font(.system(size: 16, weight: .heavy))
            .foregroundStyle(filled ? .white : ink)
            .frame(width: 44, height: 44)
            .background(RoundedRectangle(cornerRadius: 13)
                .fill(filled ? accent : Color(hex: "#FFFDF7"))
                .shadow(color: wood, radius: 0, y: 3))
            .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(wood, lineWidth: 2))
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

    /// Who may decorate: your room (you decide) and, for the house owner, the shared rooms. Only once a friend has
    /// moved in (Shannon, 16 Nov: the empty "once friends move in…" card is gone).
    @ViewBuilder
    private func decorateCard(_ house: House) -> some View {
        let rooms = store.rooms.filter { store.canManagePermissions(of: $0) }
        if !rooms.isEmpty, house.members.contains(where: { $0 != store.uid }) {
            cardBox("Who can decorate",
                    note: "Your room is only yours unless you switch a friend on. Shared spaces are for everyone unless you switch someone off.") {
                VStack(spacing: 10) {
                    ForEach(rooms) { room in permissionRow(room, house: house) }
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
            VStack(spacing: 0) {
                switchRow("Music", icon: "music.note", isOn: $musicOn) { _ in Sound.musicSettingChanged() }
                Divider().overlay(Color(hex: "#E7D7BF"))
                switchRow("Sound effects", icon: "speaker.wave.2.fill", isOn: $effectsOn) { on in if on { Sound.play("ui_pop") } }
                Divider().overlay(Color(hex: "#E7D7BF"))
                switchRow("Vibration", icon: "iphone.radiowaves.left.and.right", isOn: $hapticsOn) { on in if on { Haptics.light() } }
            }
            .padding(.horizontal, 12)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color(hex: "#FFFDF7")))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color(hex: "#D9C4A3"), lineWidth: 2))
        }
    }

    /// One sound/vibration switch, in the card's style.
    private func switchRow(_ title: String, icon: String, isOn: Binding<Bool>, changed: @escaping (Bool) -> Void) -> some View {
        Toggle(isOn: isOn) {
            Label(title, systemImage: icon)
                .font(.system(size: 15.5, weight: .bold, design: .rounded))
                .foregroundStyle(ink)
        }
        .tint(leaf)
        .frame(height: 46)
        .onChange(of: isOn.wrappedValue) { _, on in changed(on) }
    }

    /// The tree's background, one for the whole house (Shannon, 19 Nov): any member picks it; everyone sees it.
    private func backgroundCard(_ house: House) -> some View {
        cardBox("Background", note: "Everyone in \(house.name) sees the same background.") {
            VStack(spacing: 8) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(Treehouse.treeBackgrounds) { bg in
                            backgroundChoice(bg, on: bg.id == house.treeBg)
                        }
                    }
                    .padding(.vertical, 3).padding(.horizontal, 2)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("bgRow")) } action: { bgRow = $0 }
                }
                .coordinateSpace(name: "bgRow")
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { bgViewport = $0 }
                scrollCapsule
            }
        }
    }

    /// A tiny capsule under the background row that follows the scroll, so it's clear the row slides sideways
    /// (Shannon, 19 Nov). Hidden when every background fits.
    @ViewBuilder private var scrollCapsule: some View {
        let track: CGFloat = 54
        let content = max(bgRow.width, 1)
        let shown = min(1, bgViewport / content)
        if shown < 0.99 {
            let thumb = max(16, track * shown)
            let progress = min(1, max(0, -bgRow.minX / max(1, content - bgViewport)))
            ZStack(alignment: .leading) {
                Capsule().fill(wood.opacity(0.16))
                Capsule().fill(wood.opacity(0.55))
                    .frame(width: thumb)
                    .offset(x: (track - thumb) * progress)
            }
            .frame(width: track, height: 5)
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
        }
    }

    private func backgroundChoice(_ bg: Treehouse.TreeBackground, on: Bool) -> some View {
        Button {
            guard !on else { return }
            Haptics.light()
            Sound.play("ui_pop")
            store.setTreeBackground(bg.id)
        } label: {
            VStack(spacing: 5) {
                ZStack(alignment: .topTrailing) {
                    Group {
                        if let thumb = UIImage(named: bg.thumb) {
                            Image(uiImage: thumb).resizable().scaledToFill()
                        } else {
                            Color(hex: "#CFE8C0")
                        }
                    }
                    .frame(width: 64, height: 92)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(on ? accent : wood.opacity(0.55),
                                                                            lineWidth: on ? 3 : 1.5))
                    if on {
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .black))
                            .foregroundStyle(.white)
                            .frame(width: 20, height: 20)
                            .background(Circle().fill(accent))
                            .overlay(Circle().strokeBorder(.white, lineWidth: 1.5))
                            .offset(x: 5, y: -5)
                    }
                }
                Text(bg.label)
                    .font(.system(size: 11.5, weight: on ? .heavy : .bold, design: .rounded))
                    .foregroundStyle(on ? ink : soft)
                    .lineLimit(2).multilineTextAlignment(.center)
                    .frame(width: 70, height: 30, alignment: .top)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(bg.label) background")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var ownerCard: some View {
        cardBox("Treehouse name",
                note: "Deleting removes the treehouse, every room and all furniture, for everyone. It can't be undone.") {
            field("Treehouse name", text: $houseName) { store.renameHouse(houseName) }
            chunkyButton("Delete this treehouse", icon: "trash", filled: false, danger: true) {
                Haptics.warning()
                Sound.play("ui_warn")
                confirmDelete = true
            }
                .disabled(store.busy)
                .padding(.top, 4)
        }
    }

    private var leaveCard: some View {
        cardBox(note: "Your room stays on the tree, so it's all still there if you come back.") {
            chunkyButton("Move out of this treehouse", icon: "door.left.hand.open", filled: false, danger: true) {
                Haptics.warning()
                Sound.play("ui_warn")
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
