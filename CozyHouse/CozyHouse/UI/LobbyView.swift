import SwiftUI

/// "My houses": the houses you're in (tap one to switch), plus create a house or join one with a code.
/// Shown full screen when you're not in any house yet, and as a sheet from the house name in the overview
/// (then `onDone` closes it).
/// (Placeholder UI; the designers can restyle it freely, the logic is all in HouseStore.)
struct LobbyView: View {
    @EnvironmentObject var store: HouseStore
    var onDone: (() -> Void)? = nil
    @State private var joinCode = ""
    @State private var nickname = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(store.status)
                    TextField("Nickname", text: $nickname)
                        .onSubmit { store.setNickname(nickname) }
                }

                if !store.myHouses.isEmpty {
                    Section("My houses") {
                        ForEach(store.myHouses, id: \.id) { house in houseRow(house) }
                    }
                }

                Section {
                    HStack {
                        TextField("Code, e.g. K7PQ2M", text: $joinCode)
                            .font(.title3.monospaced())
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .submitLabel(.join)
                            .onSubmit { join() }
                        Button("Paste") { joinCode = UIPasteboard.general.string ?? joinCode }
                            .buttonStyle(.bordered)
                    }
                    Button {
                        join()
                    } label: {
                        Text("Join").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(store.busy || store.uid.isEmpty)
                } header: {
                    Text(store.myHouses.isEmpty ? "Join a house" : "Join another house")
                } footer: {
                    Text("You can be in several houses at once, whether you own one or not. You get your own room in each.")
                }

                Section {
                    Button("Create a house (I'm the owner)") {
                        store.setNickname(nickname)
                        Task {
                            let before = store.house?.id
                            await store.createHouse()
                            if store.house?.id != before { onDone?() }
                        }
                    }
                    .disabled(store.busy || store.uid.isEmpty)
                } header: {
                    Text("Start a new house")
                } footer: {
                    Text("You get a treehouse with a big deck, a café and a reading nook shared by everyone, plus your own room. Every player who joins gets a room too (3 players per tree).")
                }
            }
            .navigationTitle(onDone == nil ? "Cozy House" : "My houses")
            .toolbar {
                if let onDone { Button("Done") { onDone() } }
            }
            .onAppear { nickname = store.myName }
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

    private func join() {
        store.setNickname(nickname)
        Task {
            let before = store.house?.id
            await store.join(code: joinCode)
            if store.house?.id != before { onDone?() }
        }
    }
}
