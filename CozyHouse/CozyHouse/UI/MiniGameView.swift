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
/// card (→ onDone with where its coin was, for the flying coins: coins, chore marked done), "close" for the ✕ (→ onClose,
/// nothing earned).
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
    private var onDone: ((CGPoint?) -> Void)?
    private var onClose: (() -> Void)?
    private var session = 0                    // so the last game's late "hide" can't hide the next one

    /// Call as soon as a chore is tapped. A hidden web view doesn't draw, and takes a moment to start again once shown:
    /// shown early (still empty, and the layer still lets touches through), the game window's pop-in plays when the
    /// game starts instead of being over before the first frame.
    func prepare() {
        session += 1                               // a late hide from the last game mustn't undo this
        web.isHidden = false
    }

    func play(_ chore: Chore, onDone: @escaping (CGPoint?) -> Void, onClose: @escaping () -> Void) {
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
        Sound.stopLoops()                          // e.g. the watering can, if a finger was still pouring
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
        WebSounds.install("minigame-sounds", in: config.userContentController)   // the games' sounds (WebSounds.swift)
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
        case "done":
            guard currentSpec != nil else { return }          // a second tap on "done" pays once
            let then = onDone
            // The done card's coin, in the page's CSS pixels: the web view fills the screen, so these are screen points.
            let coin = (body["x"] as? Double).flatMap { x in (body["y"] as? Double).map { CGPoint(x: x, y: $0) } }
            finish()
            then?(coin)
        case "close":
            guard currentSpec != nil else { return }
            let then = onClose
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

/// The Activities tab: the chores waiting in the treehouse, room by room, with their coins. Tap one to go to its room
/// (Rumik, 18 Nov: only there; the chore waits at the bottom left of the room, and you tap it to play). A done chore leaves the list until it turns up again (Shannon, 15 Nov evening); the list checks every
/// 30 s while it's open.
struct ActivitiesSheet: View {
    @EnvironmentObject var store: HouseStore
    /// "Today's tasks": the big deck's task board (TaskBoardView).
    var onBoard: () -> Void = {}
    var onPlay: (Chore) -> Void

    private let ink = TH.brown
    private let wood = TH.honey
    /// Warm parchment with the wooden outline of the Shop drawer and House settings (Shannon, 15 Nov evening: the white
    /// sheet stood out from the rest of the art).
    private let parchment = TH.panel
    private let card = TH.card

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let now = context.date
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .center) {
                        // the wooden title tab, like House settings
                        Text("Activities").font(OB.title(22))
                            .padding(.horizontal, 16).padding(.vertical, 7)
                            // The drop shadow sits under the tab only (on the whole view it doubled the letters).
                            .background(RoundedRectangle(cornerRadius: 14).fill(TH.panel)
                                .shadow(color: TH.shadow, radius: 6, y: 3))
                            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(TH.honey, lineWidth: 2))
                        Spacer()
                        CoinPill(coins: store.wallet.coins)
                    }
                    tasksLink
                    let list = groups(at: now)
                    if list.isEmpty {
                        allDone(now: now)
                    }
                    ForEach(list, id: \.room.id) { group in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(store.displayName(of: group.room))
                                .font(OB.title(15))
                                .foregroundStyle(TH.brown)
                                .padding(.leading, 4)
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
        .presentationCornerRadius(26)
        .presentationBackground {
            UnevenRoundedRectangle(topLeadingRadius: 26, topTrailingRadius: 26)
                .fill(parchment)
                .overlay(UnevenRoundedRectangle(topLeadingRadius: 26, topTrailingRadius: 26)
                    .strokeBorder(TH.honey, lineWidth: 2))
                .padding(.bottom, -40)                // the outline's bottom edge stays off screen
        }
    }

    /// "Today's tasks 1 / 3 →": the task board, with an orange-red dot when there's something to collect.
    private var tasksLink: some View {
        let today = store.dayTasks
        let done = today.map { t in t.tasks.filter(t.isDone).count } ?? 0
        return Button(action: onBoard) {
            HStack(spacing: 10) {
                Image(systemName: "list.clipboard.fill").font(.system(size: 18, weight: .semibold))
                Text("Today's tasks").font(OB.title(15.5))
                Text("\(done) / \(today?.tasks.count ?? 3)").font(OB.text(13)).foregroundStyle(TH.soft)
                if store.rewardsWaiting > 0 {
                    Circle().fill(TH.alert).frame(width: 9, height: 9)
                }
                Spacer()
                Text("Lv \(store.level)").font(OB.title(13)).foregroundStyle(TH.soft)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold))
            }
            .foregroundStyle(TH.brown)
            .padding(.horizontal, 14).frame(height: 50)
            .thCard(radius: 18)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Today's tasks, \(done) of \(today?.tasks.count ?? 3) done. Open the task board")
    }

    private struct Group { let room: Room; let chores: [Chore] }

    /// Only the chores waiting now; rooms with none waiting aren't listed.
    private func groups(at now: Date) -> [Group] {
        let chores = store.readyChores(at: now)
        return store.rooms.compactMap { room in
            let list = chores.filter { $0.roomID == room.id }
            return list.isEmpty ? nil : Group(room: room, chores: list)
        }
    }

    /// Nothing waiting: say so, and when the next chore turns up.
    private func allDone(now: Date) -> some View {
        let next = store.chores.compactMap { store.readyAgain($0) }.filter { $0 > now }.min()
        return VStack(spacing: 6) {
            Text("All done!").font(OB.title(18))
            Text(next.map { "The next chore turns up in \(Self.duration(from: now, to: $0))." }
                 ?? "New chores turn up in a while.")
                .font(OB.text(13.5))
                .foregroundStyle(TH.soft)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 26)
        .background(RoundedRectangle(cornerRadius: 18).fill(card).shadow(color: TH.shadow, radius: 6, y: 3))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(TH.honey, lineWidth: 2))
    }

    private static func duration(from now: Date, to date: Date) -> String {
        let mins = max(1, Int(date.timeIntervalSince(now) / 60))
        return mins >= 60 ? "\(mins / 60)h \(mins % 60)m" : "\(mins)m"
    }

    /// A waiting chore (done ones aren't listed).
    private func row(_ chore: Chore, now: Date) -> some View {
        Button { onPlay(chore) } label: {
            HStack(spacing: 12) {
                // The chore's own picture (its prop from the game: the mop and bucket, the leaf basket...), with the
                // red "!" at its top right.
                choreIcon(chore)
                    .frame(width: 52, height: 52)
                    .background(RoundedRectangle(cornerRadius: 14).fill(TH.panel))
                    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(TH.honey, lineWidth: 2))
                    .overlay(alignment: .topTrailing) {
                        Text("!")
                            .font(OB.title(13))
                            .foregroundStyle(.white)
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(TH.alert))
                            .overlay(Circle().strokeBorder(TH.honey, lineWidth: 2))
                            .offset(x: 7, y: -7)
                    }
                VStack(alignment: .leading, spacing: 2) {
                    Text(chore.name).font(OB.title(15))
                    Text(chore.todo)
                        .font(OB.text(12))
                        .foregroundStyle(TH.soft)
                }
                Spacer(minLength: 4)
                HStack(spacing: 4) {
                    CoinDot(size: 14)
                    Text("+\(chore.reward)").font(OB.title(14))
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 18).fill(card).shadow(color: TH.shadow, radius: 6, y: 3))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(TH.honey, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(chore.name), \(chore.reward) coins")
    }

    /// Assets.xcassets/Chores/chore_<game> (rendered from each game's prop drawing in the HTML version; the plant
    /// is the monstera).
    @ViewBuilder
    private func choreIcon(_ chore: Chore) -> some View {
        if let image = NodeFactory.image(named: "chore_" + chore.game.id) {
            Image(uiImage: image).resizable().scaledToFit().padding(6)
        } else {
            Text("!").font(OB.title(20))
        }
    }
}
