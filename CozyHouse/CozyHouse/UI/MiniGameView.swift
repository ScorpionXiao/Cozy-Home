import SwiftUI
import WebKit

/// Plays the Activities mini-games: Minigames/minigames.html (Mia's games from the HTML version, copied out by
/// ios-dev-class-final/tools/make_minigames.py) in a clear web view over the whole screen. The page draws its own dim
/// background, the blue stitched game window (it fades and pops in), the hint, the progress bar and the "done" card.
///
/// One web view loads the page once, in the background, as soon as the game screen is up, and every chore reuses it.
/// Starting a chore is then one call into the page, startGame(spec). (Shannon, 15 Nov: the mop took about 2 s to
/// appear. Each chore used to build a new web view and load the 1.4 MB page from scratch: 1.85 s on a simulator.)
///
/// The page tells the app what happened (window.webkit.messageHandlers.cozy): "done" after the player taps the done
/// card (→ onDone: coins, chore marked done), "close" for the ✕ (→ onClose, nothing earned).
@MainActor
final class MiniGames: NSObject, ObservableObject, WKNavigationDelegate, WKScriptMessageHandler {
    static let shared = MiniGames()

    /// A game is on screen: the layer takes touches only then.
    @Published private(set) var showing = false

    /// Made (and the page starts loading) the first time something asks for it: MiniGameLayer, when the game screen
    /// appears. It stays hidden until a game starts.
    private(set) lazy var web: WKWebView = makeWebView()

    private var loaded = false
    private var missing = false
    private var pendingSpec: String?           // asked for before the page had loaded: starts when it has
    private var currentSpec: String?           // the game on screen
    private var onDone: (() -> Void)?
    private var onClose: (() -> Void)?
    private var session = 0                    // so the last game's late "hide" can't hide the next one

    /// Call as soon as a chore is tapped. A hidden web view doesn't draw, and takes a moment to start again once shown:
    /// shown early (still empty, and the layer still lets touches through), the game window's pop-in plays when the
    /// game starts instead of being over before the first frame.
    func prepare() {
        session += 1                               // a late hide from the last game mustn't undo this
        web.isHidden = false
    }

    func play(_ chore: Chore, onDone: @escaping () -> Void, onClose: @escaping () -> Void) {
        _ = web
        guard !missing else { onClose(); return }
        // JSON-encode the spec so any words in it reach the page as a plain string.
        let spec = (try? JSONSerialization.data(withJSONObject: [chore.gameSpec]))
            .flatMap { String(data: $0, encoding: .utf8) } ?? "[\"#\(chore.game.id)\"]"
        session += 1
        self.onDone = onDone
        self.onClose = onClose
        currentSpec = spec
        web.isHidden = false
        web.accessibilityElementsHidden = false
        showing = true
        if loaded { start(spec) } else { pendingSpec = spec }
    }

    /// The page's content is `visibility: hidden` while no game is on, so VoiceOver can't find the last game's words
    /// (a hidden WKWebView still shows up to accessibility).
    private static let hidePage = "document.getElementById('screen').style.visibility='hidden'"

    private func start(_ spec: String) {
        web.evaluateJavaScript("document.getElementById('screen').style.visibility='';startGame(\(spec)[0])") { _, error in
            if let error { print("Activities: startGame failed:", error.localizedDescription) }
        }
    }

    /// The game window fades out with the page's own transition (0.25 s), then the web view hides.
    private func finish() {
        currentSpec = nil
        pendingSpec = nil
        onDone = nil
        onClose = nil
        showing = false
        web.evaluateJavaScript("document.getElementById('screen').classList.remove('mgame')")
        let mine = session
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self, self.session == mine, !self.showing else { return }
            self.web.isHidden = true
            self.web.accessibilityElementsHidden = true
            self.web.evaluateJavaScript(Self.hidePage)
        }
    }

    private func makeWebView() -> WKWebView {
        let config = WKWebViewConfiguration()
        config.userContentController.add(self, name: "cozy")      // kept for the app's whole run, like `shared`
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        let web = WKWebView(frame: .zero, configuration: config)
        web.isOpaque = false
        web.backgroundColor = .clear
        web.scrollView.backgroundColor = .clear
        web.scrollView.isScrollEnabled = false
        web.scrollView.bounces = false
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.isHidden = true
        web.accessibilityElementsHidden = true
        web.navigationDelegate = self
        if let url = Bundle.main.url(forResource: "minigames", withExtension: "html") {
            web.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        } else {
            print("Activities: minigames.html is missing from the app bundle (CozyHouse/Minigames)")
            missing = true
        }
        return web
    }

    // MARK: WKNavigationDelegate

    func webView(_ web: WKWebView, didFinish navigation: WKNavigation!) {
        loaded = true
        if let spec = pendingSpec {
            pendingSpec = nil
            start(spec)
        } else {
            web.evaluateJavaScript(Self.hidePage)
        }
    }

    func webView(_ web: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        failed(error)
    }

    func webView(_ web: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        failed(error)
    }

    /// The page couldn't load: don't leave a clear layer over the game waiting for it.
    private func failed(_ error: Error) {
        print("Activities: minigames.html didn't load:", error.localizedDescription)
        guard currentSpec != nil else { return }
        let close = onClose
        finish()
        close?()
    }

    /// iOS can end the page's process while the app is in the background: load it again, and restart the game that
    /// was on screen.
    func webViewWebContentProcessDidTerminate(_ web: WKWebView) {
        loaded = false
        if let spec = currentSpec { pendingSpec = spec }
        web.reload()
    }

    // MARK: WKScriptMessageHandler

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let type = body["type"] as? String else { return }
        switch type {
        case "done", "close":
            guard currentSpec != nil else { return }          // a second tap on "done" pays once
            let then = type == "done" ? onDone : onClose
            finish()
            then?()
        case "error":
            print("Activities:", body["message"] ?? "")
        default:
            break
        }
    }
}

/// Where the shared mini-game web view sits in the game screen. Always there, but the web view is hidden and the
/// layer lets touches through until a game starts (HouseView: .allowsHitTesting(MiniGames.shared.showing)).
struct MiniGameLayer: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let box = UIView()
        box.backgroundColor = .clear
        let web = MiniGames.shared.web
        web.removeFromSuperview()
        web.frame = box.bounds
        web.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        box.addSubview(web)
        return box
    }

    func updateUIView(_ box: UIView, context: Context) {}
}

/// The Activities tab: every chore in the treehouse, room by room, with its coins. Tap one to go to its room and
/// play it. Done chores show when they turn up again.
struct ActivitiesSheet: View {
    @EnvironmentObject var store: HouseStore
    var onPlay: (Chore) -> Void

    private let ink = Color(hex: "#3B3D40")
    private let wood = Color(hex: "#5A3D29")

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let now = context.date
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Activities").font(.system(size: 24, weight: .heavy, design: .rounded))
                        Spacer()
                        CoinPill(coins: store.wallet.coins)
                    }
                    ForEach(groups(), id: \.room.id) { group in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(store.displayName(of: group.room))
                                .font(.system(size: 15, weight: .heavy, design: .rounded))
                                .foregroundStyle(Color(hex: "#8A6240"))
                            ForEach(group.chores) { chore in row(chore, now: now) }
                        }
                    }
                }
                .foregroundStyle(ink)
                .padding(.horizontal, 18).padding(.top, 22).padding(.bottom, 30)
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color(hex: "#FFFDF7"))
    }

    private struct Group { let room: Room; let chores: [Chore] }

    private func groups() -> [Group] {
        let chores = store.chores
        return store.rooms.compactMap { room in
            let list = chores.filter { $0.roomID == room.id }
            return list.isEmpty ? nil : Group(room: room, chores: list)
        }
    }

    private func row(_ chore: Chore, now: Date) -> some View {
        let ready = store.isReady(chore, at: now)
        return Button { if ready { onPlay(chore) } } label: {
            HStack(spacing: 12) {
                // The chore's own picture (its prop from the game: the mop and bucket, the leaf basket...), with the
                // red "!" at its top right while it's waiting, a green check once done.
                choreIcon(chore)
                    .frame(width: 52, height: 52)
                    .background(RoundedRectangle(cornerRadius: 14).fill(Color(hex: ready ? "#FFFDF7" : "#EFE8DD")))
                    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color(hex: "#D9C4A3"), lineWidth: 2))
                    .saturation(ready ? 1 : 0.4)
                    .overlay(alignment: .topTrailing) {
                        Text(ready ? "!" : "✓")
                            .font(.system(size: 13, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(Color(hex: ready ? "#D9503A" : "#7FA36B")))
                            .overlay(Circle().strokeBorder(wood, lineWidth: 1.8))
                            .offset(x: 7, y: -7)
                    }
                VStack(alignment: .leading, spacing: 2) {
                    Text(chore.name).font(.system(size: 15, weight: .heavy, design: .rounded))
                    Text(ready ? chore.todo : backIn(chore, now: now))
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(hex: "#8A6240"))
                }
                Spacer(minLength: 4)
                HStack(spacing: 4) {
                    CoinDot(size: 14)
                    Text("+\(chore.reward)").font(.system(size: 14, weight: .heavy, design: .rounded))
                }
                .opacity(ready ? 1 : 0.45)
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 16).fill(Color(hex: ready ? "#FFF1E2" : "#F3EEE6")))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(ready ? wood : Color(hex: "#D9CDBB"), lineWidth: 2))
        }
        .buttonStyle(.plain)
        .disabled(!ready)
        .accessibilityLabel(ready ? "\(chore.name), \(chore.reward) coins" : "\(chore.name), done. \(backIn(chore, now: now))")
    }

    /// Assets.xcassets/Chores/chore_<game> (rendered from each game's prop drawing in the HTML version; the plant
    /// is the monstera).
    @ViewBuilder
    private func choreIcon(_ chore: Chore) -> some View {
        if let image = NodeFactory.image(named: "chore_" + chore.game.id) {
            Image(uiImage: image).resizable().scaledToFit().padding(6)
        } else {
            Text("!").font(.system(size: 20, weight: .black, design: .rounded))
        }
    }

    private func backIn(_ chore: Chore, now: Date) -> String {
        guard let again = store.readyAgain(chore) else { return "" }
        let mins = max(1, Int(again.timeIntervalSince(now) / 60))
        return mins >= 60 ? "Done · back in \(mins / 60)h \(mins % 60)m" : "Done · back in \(mins)m"
    }
}
