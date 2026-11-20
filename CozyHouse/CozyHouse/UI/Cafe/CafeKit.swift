import SwiftUI
import UIKit

// The native café (Shannon, 17 Nov: rebuilt from her café sim, `ios-dev-class-final/tools/cafe-sim.src.html`).
// Everything is laid out on the sim's own 375 x 812 phone screen, in its numbers, and the board is scaled to the phone.
// The pictures are the sim's (Assets.xcassets/Cafe, `cf_*`); its data table is `Cafe/cafe_data.json`. Both come from
// `ios-dev-class-final/tools/import_cafe_assets.py`.

/// Colours, sizes and fonts from the café sim.
enum CF {
    static let board = CGSize(width: 375, height: 812)
    static let ink = Color(hex: "#4A2F1C")
    static let line = Color(hex: "#5A3D29")
    static let cream = Color(hex: "#FFF8EC")
    static let card = Color(hex: "#FEE6B7")
    static let coral = Color(hex: "#E8664A")
    static let sage = Color(hex: "#86B06A")
    static let green = Color(hex: "#5E9E48")
    static let greenEdge = Color(hex: "#3E6B2E")
    static let soft = Color(hex: "#8A6240")
    static let muted = Color(hex: "#A88A68")
    static let sheet = Color(hex: "#FFFDF7")
    static let screen = Color(hex: "#F2C690")
    static let shadow = Color(red: 90 / 255, green: 61 / 255, blue: 41 / 255).opacity(0.3)

    /// The sim's font: ui-rounded at 600/700/800.
    static func font(_ size: CGFloat, _ weight: Font.Weight = .heavy) -> Font { .system(size: size, weight: weight, design: .rounded) }
    /// Handwritten notes.
    static func note(_ size: CGFloat) -> Font { .custom("Chalkboard SE", size: size) }

    /// The sim's easing for zooms: cubic-bezier(.45, 0, .25, 1).
    static func zoom(_ seconds: Double) -> Animation { .timingCurve(0.45, 0, 0.25, 1, duration: seconds) }
}

// MARK: - The sim's data table

/// `Cafe/cafe_data.json`: the sim's `D` table, with each picture replaced by its asset name. Pictures with a size are
/// `[name, width, height]` (pixels).
final class CafeData {
    static let shared = CafeData()
    let root: [String: Any]

    private init() {
        if let url = Bundle.main.url(forResource: "cafe_data", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            root = json
        } else {
            print("Café: cafe_data.json is missing from the app bundle (CozyHouse/Cafe)")
            root = [:]
        }
    }

    func table(_ path: String...) -> [String: Any] {
        var node: Any? = root
        for key in path { node = (node as? [String: Any])?[key] }
        return node as? [String: Any] ?? [:]
    }

    /// A background picture's asset name (`bg.deck` → `cf_bg_deck`).
    /// With the treehouse's chosen sky when there's a version for it (Treehouse.roomPicture).
    func background(_ key: String) -> String { Treehouse.roomPicture(table("bg")[key] as? String ?? "cf_bg_\(key)") }

    /// A sized picture: (asset, width, height) in pixels, e.g. `sized("dk", "f", "sign_drinks")`.
    func sized(_ path: String...) -> CafePicture? {
        var node: Any? = root
        for key in path { node = (node as? [String: Any])?[key] }
        guard let list = node as? [Any], list.count >= 3, let name = list[0] as? String,
              let w = (list[1] as? NSNumber)?.doubleValue, let h = (list[2] as? NSNumber)?.doubleValue else { return nil }
        return CafePicture(name: name, size: CGSize(width: w, height: h))
    }
}

/// A picture from the café with its size in pixels.
struct CafePicture: Equatable {
    let name: String
    let size: CGSize
    var aspect: CGFloat { size.height / max(size.width, 1) }
}

/// A café picture from the asset catalog (nothing if it's missing).
struct CafeImage: View {
    let name: String
    var body: some View {
        // With the treehouse's chosen sky when the picture has a version for it (Shannon, 19 Nov).
        if let image = UIImage(named: Treehouse.roomPicture(name)) ?? UIImage(named: name) {
            Image(uiImage: image).resizable()
        } else {
            Color.clear
        }
    }
}

// MARK: - The board

/// The sim's 375 x 812 screen, scaled to fit the phone (it's the same shape, so it fills it), centred.
struct CafeBoard<Content: View>: View {
    /// The café's warm backdrop behind the board (off: see-through, for layers over the game, like the gift nook's).
    var backdrop = true
    @ViewBuilder var content: () -> Content

    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width / CF.board.width, geo.size.height / CF.board.height)
            ZStack(alignment: .topLeading) {
                Color.clear.frame(width: CF.board.width, height: CF.board.height)
                content()
            }
            .frame(width: CF.board.width, height: CF.board.height, alignment: .topLeading)
            .clipped()
            .scaleEffect(s, anchor: .topLeading)
            .offset(x: (geo.size.width - CF.board.width * s) / 2, y: (geo.size.height - CF.board.height * s) / 2)
        }
        .background(backdrop ? CF.screen.ignoresSafeArea() : nil)
        .ignoresSafeArea()
    }
}

extension View {
    /// On the café board: the view's bottom centre at (x, y), `width` x `height`.
    func standing(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> some View {
        frame(width: width, height: height).position(x: x, y: y - height / 2)
    }

    /// On the café board: the view's top-left at (x, y), `width` x `height`.
    func placed(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> some View {
        frame(width: width, height: height).position(x: x + width / 2, y: y + height / 2)
    }
}

// MARK: - HUD pieces (the sim's `.back`, `.backpill`, `.sign`, `.coins`, `#toast`)

/// The round back arrow at (14, 54).
struct CafeBackArrow: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "chevron.left")
                .font(.system(size: 17, weight: .heavy))
                .foregroundStyle(CF.ink)
                .frame(width: 40, height: 40)
                .background(Circle().fill(.white).shadow(color: CF.shadow, radius: 0, y: 3))
                .overlay(Circle().strokeBorder(CF.line, lineWidth: 2.5))
        }
        .buttonStyle(.plain)
        .placed(14, 54, 40, 40)
        .accessibilityLabel("Back")
    }
}

/// The "‹ Café" pill at (10, 51): back to the deck from a hut.
struct CafeBackPill: View {
    var label = "Café"
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Image(systemName: "chevron.left").font(.system(size: 13, weight: .black))
                Text(label).font(CF.font(14))
            }
            .foregroundStyle(CF.ink)
            .padding(.leading, 9).padding(.trailing, 13)
            .frame(height: 32)
            .background(Capsule().fill(CF.cream))
            .overlay(Capsule().strokeBorder(CF.line, lineWidth: 2.5))
        }
        .buttonStyle(.plain)
        .fixedSize()
        .position(x: 10 + 38, y: 51 + 16)
        .accessibilityLabel("Back to the café")
    }
}

/// The wooden sign, centred at the top (top 48, 146 wide).
struct CafeSign: View {
    let title: String
    let subtitle: String
    var body: some View {
        VStack(spacing: 0) {
            Text(title).font(CF.font(16)).lineLimit(1).minimumScaleFactor(0.7)
            Text(subtitle).font(CF.font(10.5)).foregroundStyle(CF.soft).lineLimit(1)
        }
        .foregroundStyle(CF.ink)
        .padding(.horizontal, 6).padding(.top, 7).padding(.bottom, 8)
        .frame(width: 146)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(LinearGradient(colors: [Color(hex: "#F7E6C6"), Color(hex: "#F1D9AE")], startPoint: .top, endPoint: .bottom))
                .overlay(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 12).fill(Color(hex: "#E3C795")).frame(height: 3).padding(.horizontal, 4)
                }
                .shadow(color: CF.shadow, radius: 0, y: 3))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(CF.line, lineWidth: 2.5))
        .position(x: CF.board.width / 2, y: 48 + 25)
        .allowsHitTesting(false)
    }
}

/// The coins pill, right 12, top 59, the coin hanging half out on the left.
struct CafeCoins: View {
    let coins: Int
    var body: some View {
        Text(coins.formatted(.number.locale(Locale(identifier: "en_US"))))
            .font(CF.font(14.5))
            .foregroundStyle(CF.ink)
            .padding(.leading, 24).padding(.trailing, 12)
            .frame(height: 30)
            .background(Capsule().fill(CF.cream))
            .overlay(Capsule().strokeBorder(CF.line, lineWidth: 2.5))
            .overlay(alignment: .leading) { GoldCoin().frame(width: 38, height: 38).offset(x: -19) }
            .fixedSize()
            .frame(width: 200, height: 30, alignment: .trailing)
            .position(x: CF.board.width - 12 - 100, y: 59 + 15)
            .allowsHitTesting(false)
            .accessibilityLabel("\(coins) coins")
    }
}

/// The toast: centred at top 104, slides in from 8 px above.
struct CafeToast: View {
    let text: String?
    var body: some View {
        ZStack {
            if let text {
                Text(text)
                    .font(CF.font(12.5))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 16).fill(CF.ink))
                    .frame(maxWidth: 310)
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(.opacity.combined(with: .offset(y: -8)))
            }
        }
        .frame(width: CF.board.width)
        .position(x: CF.board.width / 2, y: 104 + 20)
        .allowsHitTesting(false)
        .animation(.easeOut(duration: 0.25), value: text)
    }
}

/// The big coral button (the sim's `.mainbtn`).
struct CafeMainButton: View {
    let title: String
    var enabled = true
    var light = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(CF.font(enabled ? 20 : 16.5))
                .foregroundStyle(light ? CF.ink : (enabled ? .white : CF.soft))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Capsule().fill(light ? CF.cream : (enabled ? CF.coral : Color(hex: "#E4C9A8")))
                    .shadow(color: CF.shadow, radius: 0, y: 3))
                .overlay(Capsule().strokeBorder(CF.line, lineWidth: 2.5))
        }
        .buttonStyle(PressStyle())
    }
}

/// A speech bubble over a character (the sim's `.react`): pops in, gone after 1.5 s.
struct CafeReact: View {
    let text: String
    @State private var shown = false
    var body: some View {
        Text(text)
            .font(CF.font(13))
            .foregroundStyle(CF.ink)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 14).fill(.white))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(CF.line, lineWidth: 2.5))
            .scaleEffect(shown ? 1 : 0.4, anchor: .bottom)
            .opacity(shown ? 1 : 0)
            .onAppear { withAnimation(.timingCurve(0.3, 1.6, 0.5, 1, duration: 0.4)) { shown = true } }
            .fixedSize()
    }
}
