import WebKit

/// Sound and vibration for the two web pages in the app: the Activities mini-games (`Minigames/minigames.html`,
/// MiniGameView.swift) and the café sim (`Cafe/cafe.html`, CafeSimView.swift).
///
/// Both pages are copies of other projects (the HTML version's games, Shannon's café design page) and get copied again
/// when those change, so they aren't edited. Instead each gets a script of ours, run once the page has loaded, that
/// listens to what happens in it and asks the app for sounds: `minigame-sounds.js` and `cafe-sounds.js`, next to this
/// file. They post to `webkit.messageHandlers.sound`:
///
///     {s: "mg_leaf_basket", v: 0.8, h: "light"}     // a sound (0…1 loud) and/or a vibration
///     {loop: "mg_pour_soil", v: 0.9}                  // a sound that keeps going; v: 0 stops it
///
/// The sounds themselves are made in SynthActivities.swift and played by `Sound`, so the House settings switches
/// (sound effects, vibration) and the phone's silent switch apply as everywhere else.
@MainActor
final class WebSounds: NSObject, WKScriptMessageHandler {
    static let shared = WebSounds()
    static let handlerName = "sound"

    /// Adds the bridge and a page's sound script (`script`.js in the app) to a web view's content controller. Call it
    /// before the page's other user scripts, so the café's own setup draws the page again with ours already listening.
    static func install(_ script: String, in controller: WKUserContentController) {
        controller.add(shared, name: handlerName)
        guard let url = Bundle.main.url(forResource: script, withExtension: "js"),
              let source = try? String(contentsOf: url, encoding: .utf8) else {
            print("WebSounds: \(script).js is missing from the app bundle (CozyHouse/Feedback)")
            return
        }
        controller.addUserScript(WKUserScript(source: source, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
    }

    static func uninstall(from controller: WKUserContentController) {
        controller.removeScriptMessageHandler(forName: handlerName)
        Sound.stopLoops()
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any] else { return }
        let volume = Float(min(max((body["v"] as? Double) ?? 1, 0), 1))
        if let id = body["s"] as? String, Self.known(id) {
            Sound.play(id, volume: volume)
        }
        if let id = body["loop"] as? String, Self.known(id) {
            Sound.loop(id, volume: (body["v"] as? Double).map { Float(min(max($0, 0), 1)) } ?? 0)
        }
        switch body["h"] as? String {
        case "selection": Haptics.selection()
        case "light": Haptics.light()
        case "medium": Haptics.medium()
        case "success": Haptics.success()
        case "warning": Haptics.warning()
        default: break
        }
    }

    /// Only the game's own sound names.
    private static func known(_ id: String) -> Bool {
        id.count <= 40 && ["mg_", "cf_", "ui_", "deco_", "jg_", "shop_", "sfx_"].contains { id.hasPrefix($0) }
    }
}
