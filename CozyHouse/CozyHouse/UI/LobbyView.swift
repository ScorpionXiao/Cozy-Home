import SwiftUI

/// "My treehouses": your character, the treehouses you're in (tap one to switch), and a button to
/// build or join another one. Opens as a sheet from the tree's name sign; `onDone` closes it.
/// Shelved for the first launch (Shannon, 15 Nov: one tree each): only shown when GameConfig.multipleTrees is on.
///
/// Building and joining use the start screens (UI/Onboarding), and so does changing your
/// character: this sheet only sets `store.addingHouse` / `store.editingCharacter`, RootView does the rest.
struct LobbyView: View {
    @EnvironmentObject var store: HouseStore
    var onDone: (() -> Void)? = nil

    var body: some View {
        NavigationStack {
            Form {
                Section("Me") {
                    Button {
                        onDone?()
                        store.editingCharacter = true
                    } label: {
                        HStack(spacing: 12) {
                            AvatarFace(look: store.myLook, size: 44)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(store.myName).font(.body.bold())
                                Text("Change my character or name").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .foregroundStyle(.primary)
                }

                if !store.myHouses.isEmpty {
                    Section("My treehouses") {
                        ForEach(store.myHouses, id: \.id) { house in houseRow(house) }
                    }
                }

                Section {
                    Button {
                        onDone?()
                        store.addingHouse = true
                    } label: {
                        Label("Build or join another treehouse", systemImage: "plus.circle.fill")
                    }
                    .disabled(store.busy || store.uid.isEmpty)
                } footer: {
                    Text("You can live in several treehouses at once, whether you built them or not. You get your own room in each.")
                }
            }
            .navigationTitle("My treehouses")
            .toolbar {
                if let onDone { Button("Done") { onDone() } }
            }
        }
    }

    private func houseRow(_ house: House) -> some View {
        let current = house.id == store.house?.id
        return Button {
            store.switchHouse(to: house.id)
            onDone?()
        } label: {
            HStack {
                Image(systemName: house.ownerID == store.uid ? "crown.fill" : "house.fill")
                    .foregroundStyle(house.ownerID == store.uid ? Color.orange : Color.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(house.name).font(.body.bold())
                    Text("\(house.id) · \(house.ownerID == store.uid ? "you own it" : "owner: \(house.ownerName)") · \(house.members.count)/\(house.maxPlayers) players")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if current {
                    Text("Here now").font(.caption.bold()).foregroundStyle(Color.accentColor)
                } else {
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .foregroundStyle(.primary)
    }
}
