import SwiftUI
import FirebaseCore
import FirebaseAuth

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
        #if DEBUG
        // Debug builds only: launch with `-freshPlayer` to start as a brand-new player on this phone, for user testing
        // (Shannon, 17 Nov). Signs out (the sign-in survives deleting the app) and clears this phone's saved settings
        // (character, nickname, last treehouse, guide). Nothing online is deleted; the old player stays where it was.
        if firebaseReady, ProcessInfo.processInfo.arguments.contains("-freshPlayer") {
            try? Auth.auth().signOut()
            if let id = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: id) }
        }
        #endif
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

/// Decides what's on screen, following the onboarding design:
///
///     title screen → (first time: character creator) → (no treehouse yet: build or join one) → the game
///
/// Players who already have a character and a treehouse go from the title screen straight in.
struct RootView: View {
    @EnvironmentObject var store: HouseStore
    @State private var entered = false
    /// The start screens stay up until they say they're done (even though the treehouse
    /// opens in the background as soon as it's built, so the invite code can be shown).
    @State private var inFlow = false

    private var needsHome: Bool { store.house == nil && !store.loadingHouse }

    /// True while the game itself (HouseView) is on screen; it picks its own music then.
    private var inHouse: Bool {
        entered && !store.editingCharacter && !(inFlow || store.addingHouse || needsHome) && store.house != nil
    }

    var body: some View {
        ZStack {
            if !entered {
                SplashView {
                    inFlow = store.myLook?.preset == nil || needsHome
                    entered = true
                }
                .transition(.opacity)
            } else if store.editingCharacter {
                // "Change my character" from House settings (or My treehouses, when GameConfig.multipleTrees is on).
                CharacterCreatorView(look: store.myLook ?? AvatarLook(), name: store.myLook == nil ? "" : store.myName,
                                     onBack: { store.editingCharacter = false }) { look, name in
                    store.setNickname(name)
                    store.setLook(look)
                    store.editingCharacter = false
                }
                .transition(.opacity)
            } else if inFlow || store.addingHouse || needsHome {
                OnboardingFlow(start: store.myLook?.preset == nil ? .character : .choose,
                               canCancel: store.addingHouse && store.house != nil,
                               onFinish: {
                                   store.addingHouse = false
                                   store.enterOwnRoomIfNew()       // a new player starts in their own room
                                   inFlow = false
                               },
                               onCancel: {
                                   store.addingHouse = false
                                   inFlow = false
                               })
                    .onAppear { inFlow = true }
                    .transition(.opacity)
            } else if store.house != nil {
                HouseView()
                    .transition(.opacity)
            } else {
                ClimbingView(look: store.myLook, treeName: "your treehouse")
                    .transition(.opacity)
            }
        }
        #if DEBUG
        .task {
            // Debug builds: -giftNookDemo goes past the title screen on its own (HouseView then opens the gift nook).
            guard ProcessInfo.processInfo.arguments.contains("-giftNookDemo") else { return }
            for _ in 0..<80 where !store.ready { try? await Task.sleep(nanoseconds: 250_000_000) }
            inFlow = store.myLook?.preset == nil || needsHome
            entered = true
        }
        #endif
        .animation(.easeInOut(duration: 0.3), value: entered)
        .animation(.easeInOut(duration: 0.3), value: inFlow)
        .animation(.easeInOut(duration: 0.3), value: store.editingCharacter)
        .animation(.easeInOut(duration: 0.3), value: store.addingHouse)
        .task { await store.start() }
        .onChange(of: inHouse, initial: true) { _, inside in
            if !inside { Sound.music(.title) }
        }
    }
}
