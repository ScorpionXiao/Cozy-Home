import SwiftUI
import WebKit

/// Which scrapbook screen to open.
enum ScrapbookScreen: Identifiable, Equatable {
    case craft                          // the pile on the big deck: draw, stickers, give or pin
    case board                          // the noticeboard up close
    case nook(owner: String)            // a gift nook (yours, or a housemate's you may be bringing a drawing to)
    case things(selected: String?)      // your saved drawings

    var id: String {
        switch self {
        case .craft: return "craft"
        case .board: return "board"
        case .nook(let owner): return "nook_" + owner
        case .things(let selected): return "things_" + (selected ?? "")
        }
    }

    /// The noticeboard and your things show over the room (the page dims it); the others fill the screen.
    var overRoom: Bool {
        switch self {
        case .board, .things: return true
        default: return false
        }
    }
}

/// One opening of the scrapbook: which screen, and what it shows. They travel together (as the cover's item), so the
/// page always gets the data made for it. (A separate @State for the data was read before it had changed: the page
/// started with nothing and stayed brown.)
struct ScrapbookSession: Identifiable {
    let id = UUID()
    let screen: ScrapbookScreen
    let payload: String
}

/// The scrapbook: Scrapbook/scrapbook.html in a web view, like the café (CafeSimView) and the Activities games.
/// The page gets everything it shows in one go (`payload`) and reports what the player did as messages
/// (`onMessage(type, body)`); HouseView turns those into ScrapbookStore calls. The page never talks to Firebase.
struct ScrapbookView: UIViewRepresentable {
    /// JSON from `payload(for:store:scrap:)`, made once when the screen opens.
    let payload: String
    var onMessage: (String, [String: Any]) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(payload: payload, onMessage: onMessage) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        let controller = config.userContentController
        controller.add(context.coordinator, name: "scrap")
        // Any error in the page shows in Xcode's console as "Scrapbook page: …".
        controller.addUserScript(WKUserScript(source: Self.reportErrors, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        // Start the page as soon as it has loaded, with what it shows (like the café's own setup script).
        controller.addUserScript(WKUserScript(source: "try { if (!window.SB) throw new Error('the page script did not run'); SB.start(\(payload)); } catch (e) { __scrapError('start: ' + e); }",
                                              injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        let web = WKWebView(frame: .zero, configuration: config)
        web.isInspectable = true                // Safari → Develop can look inside it
        web.isOpaque = false
        web.backgroundColor = .clear
        web.scrollView.backgroundColor = .clear
        web.scrollView.isScrollEnabled = false
        web.scrollView.bounces = false
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.navigationDelegate = context.coordinator
        if let url = Bundle.main.url(forResource: "scrapbook", withExtension: "html") {
            web.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        } else {
            print("Scrapbook: scrapbook.html is missing from the app bundle (CozyHouse/Scrapbook)")
            let close = onMessage
            DispatchQueue.main.async { close("close", [:]) }            // don't leave an empty screen up
        }
        return web
    }

    func updateUIView(_ web: WKWebView, context: Context) {
        context.coordinator.onMessage = onMessage
    }

    static func dismantleUIView(_ web: WKWebView, coordinator: Coordinator) {
        web.configuration.userContentController.removeScriptMessageHandler(forName: "scrap")
    }

    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        let payload: String
        var onMessage: (String, [String: Any]) -> Void

        init(payload: String, onMessage: @escaping (String, [String: Any]) -> Void) {
            self.payload = payload
            self.onMessage = onMessage
        }

        func webView(_ web: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            print("Scrapbook: the page didn't load:", error.localizedDescription)
        }

        func webView(_ web: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            print("Scrapbook: the page didn't load:", error.localizedDescription)
        }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any], let type = body["type"] as? String else { return }
            if type == "log" {
                print("Scrapbook page:", body["message"] ?? "")
                return
            }
            DispatchQueue.main.async { self.onMessage(type, body) }
        }
    }

    /// Errors in the page go to Xcode's console, and also show on the screen in red (so a screenshot tells what broke).
    private static let reportErrors = """
    (function () {
      function show(text) {
        try { webkit.messageHandlers.scrap.postMessage({type: 'log', message: text}); } catch (x) {}
        var add = function () {
          var d = document.createElement('div');
          d.style.cssText = 'position:fixed;left:12px;right:12px;bottom:40px;z-index:999;background:#fff;color:#c00;' +
            'font:13px -apple-system,sans-serif;padding:10px;border-radius:10px;border:2px solid #c00;white-space:pre-wrap';
          d.textContent = 'Scrapbook error: ' + text;
          document.body.appendChild(d);
        };
        if (document.body) add(); else document.addEventListener('DOMContentLoaded', add);
      }
      window.__scrapError = show;
      window.addEventListener('error', function (e) { show(String(e.message) + ' (line ' + e.lineno + ')'); });
      window.addEventListener('unhandledrejection', function (e) { show('promise: ' + String(e.reason)); });
    })();
    """

    // MARK: - What the page gets

    /// Everything one screen shows, as JSON: the people in the house (name, room, round portrait), and the drawings.
    @MainActor
    static func payload(for screen: ScrapbookScreen, store: HouseStore, scrap: ScrapbookStore) -> String {
        let me = store.uid
        let members: [[String: Any]] = (store.house?.members ?? []).map { uid in
            let bedroom = store.rooms.first { $0.kind == .bedroom && $0.ownerID == uid }
            let face = AvatarArt.face(store.displayLook(of: uid)).pngData()
                .map { "data:image/png;base64," + $0.base64EncodedString() } ?? ""
            return [
                "uid": uid,
                "name": store.house?.name(of: uid) ?? "Player",
                "room": bedroom.map { store.displayName(of: $0) } ?? "",
                "face": face,
            ]
        }
        var p: [String: Any] = [
            "me": me,
            "members": members,
            "things": scrap.myThings().map { ["id": $0.id, "img": jpeg($0.image), "by": $0.by, "hung": $0.hung] as [String: Any] },
        ]
        switch screen {
        case .craft:
            p["screen"] = "craft"
        case .board:
            p["screen"] = "board"
            p["board"] = scrap.boardPages.map {
                ["id": $0.id, "img": jpeg($0.image), "by": $0.by, "hoursLeft": $0.hoursLeft,
                 "saved": $0.savedBy.contains(me)] as [String: Any]
            }
        case .nook(let owner):
            p["screen"] = "nook"
            var nook: [String: Any] = [
                "owner": owner,
                "gifts": scrap.gifts(for: owner).map {
                    ["id": $0.id, "img": jpeg($0.image), "by": $0.by, "note": $0.note, "hoursLeft": $0.hoursLeft,
                     "isNew": !$0.opened] as [String: Any]
                },
            ]
            if let carry = scrap.carry, carry.to == owner, owner != me {
                nook["carry"] = jpeg(carry.image)
            } else {
                nook["carry"] = NSNull()
            }
            p["nook"] = nook
        case .things(let selected):
            p["screen"] = "things"
            if let selected { p["selected"] = selected }
        }
        guard let data = try? JSONSerialization.data(withJSONObject: p),
              let json = String(data: data, encoding: .utf8) else { return "{\"screen\":\"craft\",\"members\":[]}" }
        return json
    }

    private static func jpeg(_ data: Data) -> String { "data:image/jpeg;base64," + data.base64EncodedString() }

    /// A page's picture from a message (a data URL) as JPEG bytes.
    static func imageData(_ value: Any?) -> Data? {
        guard let url = value as? String, let comma = url.firstIndex(of: ",") else { return nil }
        return Data(base64Encoded: String(url[url.index(after: comma)...]))
    }
}
