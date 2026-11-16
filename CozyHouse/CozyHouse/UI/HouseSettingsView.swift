import SwiftUI

/// House code, invite, players, nickname, max players, leave.
/// Same controls as before, dressed in the treehouse colours (TreeStyle.swift).
struct HouseSettingsView: View {
    @EnvironmentObject var store: HouseStore
    @Environment(\.dismiss) private var dismiss
    @State private var nickname = ""
    @State private var houseName = ""
    @State private var confirmDelete = false
    @AppStorage(Haptics.settingKey) private var hapticsOn = true
    @AppStorage(Sound.musicKey) private var musicOn = true
    @AppStorage(Sound.effectsKey) private var effectsOn = true

    var body: some View {
        NavigationStack {
            Form {
                if let house = store.house {
                    Section {
                        VStack(spacing: 12) {
                            Text("House code").font(OB.title(17)).foregroundStyle(TH.brown)
                            Text(house.id)
                                .font(OB.title(44))
                                .kerning(10)
                                .foregroundStyle(TH.brown)
                                .padding(.horizontal, 22).padding(.top, 8).padding(.bottom, 2)
                                .background(RoundedRectangle(cornerRadius: 18).fill(TH.panel))
                                .textSelection(.enabled)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        ShareLink("Send code to a teammate", item: "Join my Cozy House with code \(house.id)")
                            .font(OB.text(15))
                        Button("Copy code") {
                            UIPasteboard.general.string = house.id
                            Haptics.light()
                            Sound.play("ui_copy")
                        }
                        .font(OB.text(15))
                    } footer: {
                        footer("On the other phone: Enter → Join a friend → type this code. They get their own room on the tree automatically.")
                    }
                    .listRowBackground(TH.card)

                    Section {
                        ForEach(house.members, id: \.self) { member in
                            HStack(spacing: 10) {
                                AvatarFace(look: store.avatar(of: member), size: 30,
                                           fallback: Treehouse.look(forMemberIndex: store.lookIndex(of: member)).id)
                                    .overlay(alignment: .bottomTrailing) {
                                        Circle()
                                            .fill(isOnline(member) ? TH.sage : TH.off)
                                            .frame(width: 10, height: 10)
                                            .overlay(Circle().strokeBorder(TH.card, lineWidth: 2))
                                            .offset(x: 2, y: 2)
                                    }
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(member == store.uid ? "\(house.name(of: member)) (you)" : house.name(of: member))
                                        .font(OB.title(15, heavy: false))
                                    if let room = whereIs(member) {
                                        Text(room).font(OB.text(11.5)).foregroundStyle(TH.soft)
                                    }
                                }
                                Spacer()
                                if member == house.ownerID {
                                    Text("Owner")
                                        .font(OB.text(11)).foregroundStyle(TH.butter)
                                        .padding(.horizontal, 10).padding(.vertical, 3)
                                        .background(Capsule().fill(TH.brown))
                                }
                            }
                            .padding(.vertical, 5)
                        }
                        if store.isOwner {
                            Stepper("Max players: \(house.maxPlayers)",
                                    value: Binding(get: { house.maxPlayers }, set: { Haptics.selection(); Sound.play("ui_tab"); store.setMaxPlayers($0) }),
                                    in: max(1, house.members.count)...max(GameConfig.maxPlayersLimit, house.members.count, house.maxPlayers))
                                .font(OB.text(15))
                        }
                    } header: {
                        THHeader(text: "Players (\(house.members.count)/\(house.maxPlayers))")
                    }
                    .listRowBackground(TH.card)

                    // Who may decorate: your bedroom (you decide) and, for the house owner, the shared rooms.
                    ForEach(store.rooms.filter { store.canManagePermissions(of: $0) }) { room in
                        permissionSection(room, house: house)
                    }

                    Section {
                        TextField("Nickname", text: $nickname)
                            .font(OB.text(15))
                            .onSubmit { Haptics.light(); Sound.play("ui_save"); store.setNickname(nickname) }
                        Button("Save nickname") { Haptics.light(); Sound.play("ui_save"); store.setNickname(nickname) }
                            .font(OB.text(15))
                        Toggle("Music", isOn: $musicOn)
                            .font(OB.text(15))
                            .onChange(of: musicOn) { _, _ in Sound.shared.musicSettingChanged() }
                        Toggle("Sound effects", isOn: $effectsOn)
                            .font(OB.text(15))
                            .onChange(of: effectsOn) { _, on in if on { Sound.play("ui_pop") } }
                        Toggle("Vibration", isOn: $hapticsOn)
                            .font(OB.text(15))
                            .onChange(of: hapticsOn) { _, on in if on { Haptics.light() } }
                        Text("Player ID: \(store.uid.prefix(8))…")
                            .font(OB.text(11)).foregroundStyle(TH.soft)
                    } header: {
                        THHeader(text: "Me")
                    }
                    .listRowBackground(TH.card)

                    if store.isOwner {
                        Section {
                            TextField("House name", text: $houseName)
                                .font(OB.text(15))
                                .onSubmit { Haptics.light(); Sound.play("ui_save"); store.renameHouse(houseName) }
                            Button("Save name") { Haptics.light(); Sound.play("ui_save"); store.renameHouse(houseName) }
                                .font(OB.text(15))
                        } header: {
                            THHeader(text: "House name")
                        }
                        .listRowBackground(TH.card)
                        Section {
                            Button("Delete this house", role: .destructive) { Haptics.warning(); Sound.play("ui_warn"); confirmDelete = true }
                                .font(OB.text(15))
                                .foregroundStyle(TH.danger)
                                .disabled(store.busy)
                        } footer: {
                            footer("Removes the house, every room and all furniture for all players. This can't be undone.")
                        }
                        .listRowBackground(TH.card)
                    } else {
                        Section {
                            Button("Leave house", role: .destructive) {
                                Haptics.warning()
                                Sound.play("ui_warn")
                                dismiss()
                                Task { await store.leaveHouse() }
                            }
                            .font(OB.text(15))
                            .foregroundStyle(TH.danger)
                        }
                        .listRowBackground(TH.card)
                    }
                }
            }
            .thList()
            // Our own title bar: the system one wraps the Done button in a glass ring.
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                THSheetHeader(title: "House") { dismiss() }
            }
            .onAppear {
                nickname = store.myName
                houseName = store.house?.name ?? ""
            }
            .confirmationDialog("Delete \(store.house?.name ?? "this house") for everyone?",
                                isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete house", role: .destructive) {
                    Haptics.medium()
                    dismiss()
                    Task { await store.deleteHouse() }
                }
                Button("Cancel", role: .cancel) {}
            }
        }
        .presentationBackground(TH.panel)
    }

    /// One switch per other player: on = they may decorate this room.
    @ViewBuilder
    private func permissionSection(_ room: Room, house: House) -> some View {
        let others = house.members.filter { $0 != store.uid && $0 != room.ownerID }
        Section {
            if others.isEmpty {
                Text("No other players yet").font(OB.text(14)).foregroundStyle(TH.soft)
            }
            ForEach(others, id: \.self) { member in
                if room.kind == .shared && member == house.ownerID {
                    EmptyView()
                } else {
                    Toggle(isOn: Binding(
                        get: { store.canEdit(room, player: member) },
                        set: { Haptics.selection(); Sound.play("ui_pop"); store.setPermission($0, for: member, in: room) })) {
                        HStack(spacing: 10) {
                            AvatarFace(look: store.avatar(of: member), size: 26,
                                       fallback: Treehouse.look(forMemberIndex: store.lookIndex(of: member)).id)
                            Text(house.name(of: member)).font(OB.title(15, heavy: false))
                        }
                        .padding(.vertical, 4)
                    }
                    .tint(TH.sage)
                }
            }
        } header: {
            THHeader(text: "Who can decorate \(store.displayName(of: room))")
        } footer: {
            footer(room.kind == .bedroom
                   ? "Only you can decorate your room unless you switch a player on here."
                   : "Everyone can decorate shared rooms unless you switch a player off here.")
        }
        .listRowBackground(TH.card)
    }

    private func footer(_ text: String) -> some View {
        Text(text).font(OB.text(12)).foregroundStyle(TH.soft)
    }

    private func isOnline(_ uid: String) -> Bool {
        uid == store.uid || (store.presence[uid]?.isOnline ?? false)
    }

    private func whereIs(_ uid: String) -> String? {
        guard uid != store.uid, let p = store.presence[uid], p.isOnline,
              let room = store.rooms.first(where: { $0.id == p.roomID }) else { return nil }
        return "in \(store.displayName(of: room))"
    }
}
