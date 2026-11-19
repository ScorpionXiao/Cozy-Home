import SwiftUI
import WebKit

/// The café for the beta (Shannon, 17 Nov): her café sim from the design project (`cafe-deck-sim.html`, copied to
/// `Cafe/cafe.html`), full-screen, starting on the café deck: the drinks hut, the greenhouse, giving with the recipe
/// card, the gift nook. It runs on its own for now, with stand-in friends (Lisa, Jo) and its own coins.
///
/// Inside the page: the design page around the phone is hidden and the phone fills the screen. The back arrow (and the
/// Tree button) on the café deck come back to the app's tree; anywhere else in the sim (a friend's deck after giving)
/// they come back to the café deck.
struct CafeSimView: UIViewRepresentable {
    /// You in the café: your nickname and your character from the app (Shannon, 17 Nov: the same character as in the
    /// game, not the sim's stand-in). Nil character: the sim's own.
    var myName: String
    var myCharacter: String?
    var onClose: () -> Void

    static let background = UIColor(red: 0xF2 / 255, green: 0xC6 / 255, blue: 0x90 / 255, alpha: 1)

    func makeCoordinator() -> Coordinator { Coordinator(onClose: onClose) }

    func makeUIView(context: Context) -> WKWebView {
        let controller = WKUserContentController()
        controller.add(context.coordinator, name: "cafe")
        WebSounds.install("cafe-sounds", in: controller)    // first, so the setup below draws the café with it listening
        controller.addUserScript(WKUserScript(source: Self.setup, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        if let me = meScript() {
            controller.addUserScript(WKUserScript(source: me, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        }
        let config = WKWebViewConfiguration()
        config.userContentController = controller
        let web = WKWebView(frame: .zero, configuration: config)
        web.isOpaque = false
        web.backgroundColor = Self.background
        web.scrollView.backgroundColor = Self.background
        web.scrollView.isScrollEnabled = false
        web.scrollView.bounces = false
        web.scrollView.contentInsetAdjustmentBehavior = .never
        if let url = Bundle.main.url(forResource: "cafe", withExtension: "html") {
            web.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        } else {
            print("Café: cafe.html is missing from the app bundle (CozyHouse/Cafe)")
        }
        return web
    }

    func updateUIView(_ web: WKWebView, context: Context) {}

    /// Puts your character's picture in place of the sim's "you" (standing, sipping, biting: the same picture; the
    /// round face: the top of it) and your name, then draws the café again.
    private func meScript() -> String? {
        let nameJSON = (try? JSONEncoder().encode(myName)).flatMap { String(data: $0, encoding: .utf8) } ?? "\"You\""
        var js = "try { PLAYERS.you.n = \(nameJSON);"
        if let id = myCharacter, let character = Characters.named(id),
           let front = NodeFactory.image(named: character.picture(.front)), let png = front.pngData() {
            let body = "data:image/png;base64," + png.base64EncodedString()
            var face = body
            if let cg = front.cgImage {
                let side = min(cg.width, cg.height)
                if let top = cg.cropping(to: CGRect(x: 0, y: 0, width: side, height: side)),
                   let facePNG = UIImage(cgImage: top).pngData() {
                    face = "data:image/png;base64," + facePNG.base64EncodedString()
                }
            }
            js += " P['c2_you'] = P['c2_you_sip'] = P['c2_you_bite'] = '\(body)'; P['c2_you_face'] = '\(face)';"
        }
        js += " CAFE.render(); } catch (err) {}"
        return js
    }

    static func dismantleUIView(_ web: WKWebView, coordinator: Coordinator) {
        web.configuration.userContentController.removeScriptMessageHandler(forName: "cafe")
        WebSounds.uninstall(from: web.configuration.userContentController)
    }

    final class Coordinator: NSObject, WKScriptMessageHandler {
        let onClose: () -> Void
        init(onClose: @escaping () -> Void) { self.onClose = onClose }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.body as? String == "close" else { return }
            DispatchQueue.main.async { self.onClose() }
        }
    }

    /// Runs once the page has loaded: the phone fills the screen, the café deck first, and the way out.
    private static let setup = #"""
    (function () {
      var st = document.createElement('style');
      st.textContent =
        'html,body{margin:0!important;padding:0!important;background:#F2C690!important;overflow:hidden!important;height:100%}' +
        '.wrap{max-width:none!important;padding:0!important;margin:0!important}' +
        '.wrap>*:not(.cols),.spec,.phonecol>*:not(.device){display:none!important}' +
        '.cols{display:block!important;margin:0!important}' +
        '.phonecol{position:static!important;width:auto!important}' +
        '.device{position:fixed!important;left:0;top:0;width:375px!important;height:812px!important;padding:0!important;' +
        'margin:0!important;border-radius:0!important;background:none!important;box-shadow:none!important;transform-origin:0 0}' +
        '#screen{border-radius:0!important}' +
        '.sbar,.island,.homebar,#ui .tb{display:none!important}';
      document.head.appendChild(st);
      var dev = document.querySelector('.device');
      function fit() {
        var w = innerWidth, h = innerHeight, s = Math.min(w / 375, h / 812);
        dev.style.transform = 'translate(' + ((w - 375 * s) / 2) + 'px,' + ((h - 812 * s) / 2) + 'px) scale(' + s + ')';
      }
      fit();
      addEventListener('resize', fit);
      document.addEventListener('click', function (e) {
        var t = e.target.closest && e.target.closest('.back[data-go="tree"], .treebtn');
        if (!t) return;
        e.stopPropagation();
        e.preventDefault();
        if (window.CAFE && CAFE.S.screen === 'deck') webkit.messageHandlers.cafe.postMessage('close');
        else if (window.CAFE) CAFE.go('deck');
      }, true);
      try { CAFE.S.screen = 'deck'; CAFE.render(); } catch (err) {}
    })();
    """#
}
