import SwiftUI

/// House code, invite, players, nickname, max players, leave.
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
                        VStack(spacing: 6) {
                            Text("House code").font(.headline)
                            Text(house.id)
                                .font(.system(size: 44, weight: .bold, design: .monospaced))
                                .kerning(4)
                                .textSelection(.enabled)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        ShareLink("Send code to a teammate", item: "Join my Cozy House with code \(house.id)")
                        Button("Copy code") {
                            UIPasteboard.general.string = house.id
                            Haptics.light()
                            Sound.play("ui_copy")
                        }
                    } footer: {
                        Text("On the other phone: Enter → Join a friend → type this code. They get their own room on the tree automatically.")
                    }

                    Section("Players (\(house.members.count)/\(house.maxPlayers))") {
                        ForEach(house.members, id: \.self) { member in
                            HStack {
                                Circle()
                                    .fill(isOnline(member) ? Color.green : Color.secondary.opacity(0.3))
                                    .frame(width: 8, height: 8)
                                Text(member == store.uid ? "\(house.name(of: member)) (you)" : house.name(of: member))
                                Spacer()
                                if member == house.ownerID {
                                    Text("Owner").font(.caption).foregroundStyle(.secondary)
                                }
                                if let room = whereIs(member) {
                                    Text(room).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                        if store.isOwner {
                            Stepper("Max players: \(house.maxPlayers)",
                                    value: Binding(get: { house.maxPlayers }, set: { store.setMaxPlayers($0) }),
                                    in: max(1, house.members.count)...max(GameConfig.maxPlayersLimit, house.members.count, house.maxPlayers))
                        }
                    }

                    // Who may decorate: your bedroom (you decide) and, for the house owner, the shared rooms.
                    ForEach(store.rooms.filter { store.canManagePermissions(of: $0) }) { room in
                        permissionSection(room, house: house)
                    }

                    Section("Me") {
                        TextField("Nickname", text: $nickname)
                            .onSubmit { store.setNickname(nickname) }
                        Button("Save nickname") { store.setNickname(nickname) }
                        Toggle("Music", isOn: $musicOn)
                            .onChange(of: musicOn) { _, _ in Sound.shared.musicSettingChanged() }
                        Toggle("Sound effects", isOn: $effectsOn)
                            .onChange(of: effectsOn) { _, on in if on { Sound.play("ui_pop") } }
                        Toggle("Vibration", isOn: $hapticsOn)
                            .onChange(of: hapticsOn) { _, on in if on { Haptics.light() } }
                        Text("Player ID: \(store.uid.prefix(8))…")
                            .font(.caption2).foregroundStyle(.secondary)
                    }

                    if store.isOwner {
                        Section("House name") {
                            TextField("House name", text: $houseName)
                                .onSubmit { store.renameHouse(houseName) }
                            Button("Save name") { store.renameHouse(houseName) }
                        }
                        Section {
                            Button("Delete this house", role: .destructive) { Haptics.warning(); Sound.play("ui_warn"); confirmDelete = true }
                                .disabled(store.busy)
                        } footer: {
                            Text("Removes the house, every room and all furniture for all players. This can't be undone.")
                        }
                    } else {
                        Section {
                            Button("Leave house", role: .destructive) {
                                Haptics.warning()
                                Sound.play("ui_warn")
                                dismiss()
                                Task { await store.leaveHouse() }
                            }
                        }
                    }
                }
            }
            .navigationTitle("House")
            .toolbar { Button("Done") { dismiss() } }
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
    }

    /// One switch per other player: on = they may decorate this room.
    @ViewBuilder
    private func permissionSection(_ room: Room, house: House) -> some View {
        let others = house.members.filter { $0 != store.uid && $0 != room.ownerID }
        Section {
            if others.isEmpty {
                Text("No other players yet").foregroundStyle(.secondary)
            }
            ForEach(others, id: \.self) { member in
                if room.kind == .shared && member == house.ownerID {
                    EmptyView()
                } else {
                    Toggle(house.name(of: member), isOn: Binding(
                        get: { store.canEdit(room, player: member) },
                        set: { store.setPermission($0, for: member, in: room) }))
                }
            }
        } header: {
            Text("Who can decorate \(store.displayName(of: room))")
        } footer: {
            Text(room.kind == .bedroom
                 ? "Only you can decorate your room unless you switch a player on here."
                 : "Everyone can decorate shared rooms unless you switch a player off here.")
        }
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
