import SwiftUI

/// House code, invite, players, nickname, max players, leave.
struct HouseSettingsView: View {
    @EnvironmentObject var store: HouseStore
    @Environment(\.dismiss) private var dismiss
    @State private var nickname = ""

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
                        Button("Copy code") { UIPasteboard.general.string = house.id }
                    } footer: {
                        Text("On the other phone, type this code under \"Join a house\". They get their own bedroom automatically.")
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
                                    in: max(1, house.members.count)...GameConfig.maxPlayersLimit)
                        }
                    }

                    Section("Me") {
                        TextField("Nickname", text: $nickname)
                            .onSubmit { store.setNickname(nickname) }
                        Button("Save nickname") { store.setNickname(nickname) }
                        Text("Player ID: \(store.uid.prefix(8))…")
                            .font(.caption2).foregroundStyle(.secondary)
                    }

                    if !store.isOwner {
                        Section {
                            Button("Leave house", role: .destructive) {
                                dismiss()
                                Task { await store.leaveHouse() }
                            }
                        }
                    }
                }
            }
            .navigationTitle("House")
            .toolbar { Button("Done") { dismiss() } }
            .onAppear { nickname = store.myName }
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
