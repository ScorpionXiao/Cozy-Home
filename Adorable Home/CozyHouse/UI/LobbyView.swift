import SwiftUI

/// Shown when you're not in a house yet: pick a nickname, create a house or join one.
/// (Placeholder UI; the designers can restyle it freely, the logic is all in HouseStore.)
struct LobbyView: View {
    @EnvironmentObject var store: HouseStore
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

                Section {
                    Button("Create a house (I'm the owner)") {
                        store.setNickname(nickname)
                        Task { await store.createHouse() }
                    }
                    .disabled(store.busy || store.uid.isEmpty)
                } header: {
                    Text("Start a new house")
                } footer: {
                    Text("You get a living room shared by everyone, plus your own bedroom. Every player who joins gets a bedroom too.")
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
                    Text("Join a house")
                }
            }
            .navigationTitle("Cozy House")
            .onAppear { nickname = store.myName }
        }
    }

    private func join() {
        store.setNickname(nickname)
        Task { await store.join(code: joinCode) }
    }
}
