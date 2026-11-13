import SwiftUI
import FirebaseCore

@main
struct CozyHouseApp: App {
    @StateObject private var store: HouseStore
    @Environment(\.scenePhase) private var scenePhase
    private let firebaseReady: Bool

    init() {
        // Reads GoogleService-Info.plist from the app bundle (README Step 2).
        // Without it, show a help screen instead of crashing.
        if Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil {
            FirebaseApp.configure()
            firebaseReady = true
        } else {
            firebaseReady = false
        }
        _store = StateObject(wrappedValue: HouseStore())
    }

    var body: some Scene {
        WindowGroup {
            if firebaseReady {
                RootView()
                    .environmentObject(store)
                    // The game has its own light, cozy colors. Without this, phones in Dark Mode
                    // turn all text white on our light backgrounds.
                    .preferredColorScheme(.light)
            } else {
                ContentUnavailableView("GoogleService-Info.plist is missing",
                                       systemImage: "exclamationmark.triangle",
                                       description: Text("Download it from the Firebase console and put it in the CozyHouse folder (README Step 2)."))
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active && firebaseReady { store.refreshPresence() }
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: HouseStore

    var body: some View {
        Group {
            if store.house != nil {
                HouseView()
            } else {
                LobbyView()
            }
        }
        .task { await store.start() }
    }
}
