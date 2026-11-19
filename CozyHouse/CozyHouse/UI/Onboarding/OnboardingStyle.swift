import SwiftUI
import UIKit
import CoreText

/// Colours, fonts and small building blocks shared by the start screens (splash, character
/// creator, build or join a treehouse). They follow the team's onboarding design: every screen
/// is laid out on a 402 x 874 board, exactly like the design, and the board is scaled to the phone.
enum OB {
    static let brown = Color(hex: "#996C42")
    static let gold = Color(hex: "#DFBA72")
    static let butter = Color(hex: "#FFFFBC")
    static let cream = Color(hex: "#FFECBD")
    static let paper = Color(hex: "#FDFAF1")
    static let white = Color(hex: "#FFFBF0")
    static let soft = Color(hex: "#B08A63")
    static let green = Color(hex: "#A1BC71")
    static let peach = Color(hex: "#E9A27E")

    /// The design's board size.
    static let board = CGSize(width: 402, height: 874)

    // MARK: Fonts
    //
    // Titles use the rounded system font (OB.title). Quicksand (small text) is in the Fonts folder, with Grandstander,
    // which is no longer used.
    // They're registered here when first used, so nothing has to be added to Info.plist.
    // If a font file is missing, the rounded system font is used instead.

    private static var fontsRegistered = false

    private static func registerFonts() {
        guard !fontsRegistered else { return }
        fontsRegistered = true
        for file in ["Grandstander-Bold", "Grandstander-ExtraBold", "Quicksand-Medium", "Quicksand-SemiBold"] {
            let url = Bundle.main.url(forResource: file, withExtension: "ttf")
                ?? Bundle.main.url(forResource: file, withExtension: "ttf", subdirectory: "Fonts")
            if let url {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            } else {
                print("Fonts: \(file).ttf is not in the app bundle")
            }
        }
    }

    private static func font(_ name: String, _ size: CGFloat, _ fallback: Font.Weight) -> Font {
        registerFonts()
        if UIFont(name: name, size: size) != nil { return .custom(name, fixedSize: size) }
        return .system(size: size, weight: fallback, design: .rounded)
    }

    /// Titles and buttons, everywhere in the app: the treehouse's own title font, the rounded system font in heavy
    /// (Rumik, 18 Nov: one title font for the whole app, the treehouse's, instead of Grandstander).
    static func title(_ size: CGFloat, heavy: Bool = true) -> Font {
        .system(size: size, weight: heavy ? .heavy : .bold, design: .rounded)
    }

    /// Quicksand: everything small.
    static func text(_ size: CGFloat, medium: Bool = false) -> Font {
        medium ? font("QuicksandLight-Medium", size, .medium) : font("QuicksandLight-SemiBold", size, .semibold)
    }
}

/// The 402 x 874 design board, scaled to fill the phone. Children are placed with `.at(x, y)`
/// using the design's own numbers. `lift` slides the board up while the keyboard is open.
struct Artboard<Content: View>: View {
    var lift: CGFloat = 0
    var background: Color = OB.paper
    @ViewBuilder var content: () -> Content

    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width / OB.board.width, geo.size.height / OB.board.height)
            ZStack(alignment: .topLeading) {
                Color.clear.frame(width: OB.board.width, height: OB.board.height)
                content()
            }
            .frame(width: OB.board.width, height: OB.board.height, alignment: .topLeading)
            .offset(y: -lift)
            .scaleEffect(s, anchor: .top)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
        }
        .background(background.ignoresSafeArea())
        .ignoresSafeArea()
        .animation(.easeOut(duration: 0.25), value: lift)
    }
}

extension View {
    /// Place a view on the board: its top-left corner at (x, y).
    func at(_ x: CGFloat, _ y: CGFloat) -> some View {
        offset(x: x, y: y)
    }

    /// Place a view on the board with a fixed size: top-left corner at (x, y).
    func box(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, alignment: Alignment = .center) -> some View {
        frame(width: width, height: height, alignment: alignment).offset(x: x, y: y)
    }

    /// The little up-and-down hop of a happy character.
    func hopping() -> some View { modifier(Hop()) }
}

private struct Hop: ViewModifier {
    @State private var up = false
    func body(content: Content) -> some View {
        content
            .offset(y: up ? -12 : 0)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.55).repeatForever(autoreverses: true)) { up = true }
            }
    }
}

/// Buttons sink a little when pressed.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .offset(y: configuration.isPressed ? 2 : 0)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}

/// The big brown button at the bottom of every start screen.
struct OBButton: View {
    let title: String
    var arrow = false
    var size: CGFloat = 32
    var radius: CGFloat = 22
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Text(title).font(OB.title(size)).kerning(1).padding(.top, 6)
                if arrow {
                    Image(systemName: "arrow.right").font(.system(size: size * 0.72, weight: .heavy))
                }
            }
            .foregroundStyle(enabled ? OB.butter : OB.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: radius).fill(enabled ? OB.brown : Color(hex: "#E3CFA8")))
        }
        .buttonStyle(PressStyle())
        .disabled(!enabled)
    }
}

/// Round back button, top left.
struct OBBackButton: View {
    let action: () -> Void
    var body: some View {
        Button {
            Sound.play("ui_back")
            action()
        } label: {
            Image(systemName: "chevron.left")
                .font(.system(size: 19, weight: .heavy))
                .foregroundStyle(OB.brown)
                .frame(width: 46, height: 46)
                .background(Circle().fill(OB.cream))
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("Back")
    }
}

/// The two stacked, slightly turned cards behind a form.
struct TiltCard: View {
    let top: CGFloat
    let height: CGFloat
    let degrees: Double

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 34).fill(OB.butter)
                .box(24, top, 358, height)
            RoundedRectangle(cornerRadius: 38).fill(OB.gold)
                .frame(width: 366, height: height + 8)
                .rotationEffect(.degrees(degrees))
                .at(18, top - 4)
        }
        .frame(width: OB.board.width, height: OB.board.height, alignment: .topLeading)
        .allowsHitTesting(false)
    }
}

/// One of the design's icons (Assets.xcassets/Onboarding/ob_ic_*), tinted.
struct OBIcon: View {
    let name: String
    var size: CGFloat
    var color: Color = OB.brown

    var body: some View {
        Group {
            if let image = NodeFactory.image(named: "ob_ic_" + name) {
                Image(uiImage: image).renderingMode(.template).resizable().scaledToFit()
            } else {
                Color.clear
            }
        }
        .frame(width: size, height: size)
        .foregroundStyle(color)
    }
}

/// A piece of the big tree picture. `sx`, `sy`: which part, measured on a 402-wide tree;
/// `zoom`: how much bigger than that it's drawn. `empty`: the new tree, before friends move in.
struct TreeCrop: View {
    var empty = false
    let width: CGFloat
    let height: CGFloat
    var zoom: CGFloat = 1
    let sx: CGFloat
    let sy: CGFloat

    var body: some View {
        let tree = Treehouse.catalog.tree
        let drawn = OB.board.width * zoom
        ZStack(alignment: .topLeading) {
            Color(hex: "#9ED3E8").frame(width: width, height: height)
            if let image = NodeFactory.image(named: empty ? Treehouse.emptyTreePicture : tree.img)
                ?? NodeFactory.image(named: tree.img) {
                Image(uiImage: image).resizable()
                    .frame(width: drawn, height: drawn * CGFloat(tree.h / tree.w))
                    .offset(x: -sx * zoom, y: -sy * zoom)
            }
        }
        .frame(width: width, height: height, alignment: .topLeading)
        .clipped()
    }
}

/// A turned photo card with a window onto the tree. Things inside (`content`) are placed with
/// `.at(x, y)` from the window's top-left corner, as in the design.
struct TreeWindow<Content: View>: View {
    var empty = false
    let width: CGFloat          // outside size, with the 6-point frame
    let height: CGFloat
    var zoom: CGFloat = 1
    let sx: CGFloat
    let sy: CGFloat
    var degrees: Double = 0
    @ViewBuilder var content: () -> Content

    var body: some View {
        TreeCrop(empty: empty, width: width - 12, height: height - 12, zoom: zoom, sx: sx, sy: sy)
            .clipShape(RoundedRectangle(cornerRadius: 24))
            .overlay(alignment: .topLeading) {
                ZStack(alignment: .topLeading) {
                    Color.clear.frame(width: width - 12, height: height - 12)
                    content()
                }
                .frame(width: width - 12, height: height - 12, alignment: .topLeading)
            }
            .padding(6)
            .background(RoundedRectangle(cornerRadius: 30).fill(OB.white))
            .overlay(RoundedRectangle(cornerRadius: 31).strokeBorder(OB.gold, lineWidth: 2).padding(-2))
            .rotationEffect(.degrees(degrees))
    }
}

/// The wooden name sign hanging over a tree window. Sits centred on the window's top edge.
struct OBPlaque: View {
    let title: String
    var sub: String = ""
    var windowWidth: CGFloat

    var body: some View {
        VStack(spacing: 1) {
            Text(title).font(OB.title(21)).foregroundStyle(Color(hex: "#6B4226")).lineLimit(1)
            if !sub.isEmpty {
                Text(sub.uppercased()).font(OB.text(10)).kerning(1.6).foregroundStyle(Color(hex: "#9A7A55"))
            }
        }
        .padding(.horizontal, 18).padding(.top, 7).padding(.bottom, 6)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: "#FBEFD6")).shadow(color: Color(hex: "#5A3D29").opacity(0.25), radius: 0, y: 3))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color(hex: "#E7CFA4"), lineWidth: 1.5).padding(3.5))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color(hex: "#8A5A35"), lineWidth: 2.5))
        .fixedSize()
        .frame(width: windowWidth - 12, alignment: .center)
        .offset(y: -18)
    }
}

/// The small white label that points at a room on the tree ("Your peach pod").
struct OBTreeLabel: View {
    let text: String
    var face: AvatarLook? = nil     // nil = a green dot

    var body: some View {
        HStack(spacing: 6) {
            if let face {
                AvatarFace(look: face, size: 22)
            } else {
                Circle().fill(Color(hex: "#5B8A4C")).frame(width: 13, height: 13)
                    .overlay(Circle().strokeBorder(Color(hex: "#3F6A35"), lineWidth: 2))
                    .padding(.leading, 3)
            }
            Text(text).font(OB.text(12.5)).foregroundStyle(Color(hex: "#3B332D"))
        }
        .padding(.leading, 4).padding(.trailing, 11).padding(.vertical, 3)
        .background(Capsule().fill(Color(hex: "#FFFDF7")))
        .overlay(Capsule().strokeBorder(Color(hex: "#A9C48E"), lineWidth: 2))
        .fixedSize()
    }
}

/// A speech bubble next to a character.
struct OBBubble: View {
    let text: String

    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 6, bottomTrailingRadius: 18, topTrailingRadius: 18)
        Text(text).font(OB.text(16)).foregroundStyle(OB.brown)
            .padding(.horizontal, 15).padding(.vertical, 9)
            .background(shape.fill(OB.white))
            .overlay(shape.strokeBorder(OB.gold, lineWidth: 2))
            .fixedSize()
    }
}

/// A house code, one big tile per digit.
struct OBCodeTiles: View {
    let code: String
    var tileHeight: CGFloat = 60
    var fill: Color = OB.white

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Array(code.enumerated()), id: \.offset) { pair in
                Text(String(pair.element))
                    .font(OB.title(30)).foregroundStyle(OB.brown).padding(.top, 4)
                    .frame(maxWidth: .infinity).frame(height: tileHeight)
                    .background(RoundedRectangle(cornerRadius: 16).fill(fill))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("House code \(code.map(String.init).joined(separator: " "))")
    }
}

/// A short message that slides in at the top and goes away by itself.
struct OBToast: View {
    let text: String
    var body: some View {
        Text(text)
            .font(OB.text(14)).foregroundStyle(Color(hex: "#FFF8E9"))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 16).fill(Color(hex: "#3B332D")))
            .frame(maxWidth: 330)
    }
}

/// "Climbing up to Acorn Hideout…": shown for a moment on the way into a treehouse.
struct ClimbingView: View {
    let look: AvatarLook?
    let treeName: String
    var empty = false

    var body: some View {
        ZStack {
            GeometryReader { geo in
                if let image = NodeFactory.image(named: empty ? Treehouse.emptyTreePicture : Treehouse.catalog.tree.img)
                    ?? NodeFactory.image(named: Treehouse.catalog.tree.img) {
                    let height = geo.size.width * image.size.height / max(image.size.width, 1)
                    Image(uiImage: image).resizable()
                        .frame(width: geo.size.width, height: height)
                        .offset(y: -(height - geo.size.height) * 0.62)
                }
            }
            LinearGradient(colors: [OB.paper.opacity(0.15), OB.paper.opacity(0.55)], startPoint: .top, endPoint: .bottom)
            VStack(spacing: 14) {
                if let look {
                    AvatarView(look: look, width: 120).hopping()
                }
                Text("Climbing up to \(treeName)…")
                    .font(OB.title(22)).foregroundStyle(Color(hex: "#6B4226"))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 18).padding(.top, 9).padding(.bottom, 7)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: "#FBEFD6")))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color(hex: "#8A5A35"), lineWidth: 2.5))
            }
            .padding(30)
        }
        .background(OB.paper)
        .ignoresSafeArea()
    }
}

// MARK: - Blue sky with white clouds (title screen and character creator)

/// The sky behind the title screen and the character creator: the soft blue of the recoloured
/// tree picture, a little deeper at the top. Fills the whole phone (put it behind the Artboard).
struct SkyGradient: View {
    var body: some View {
        LinearGradient(stops: [
            .init(color: Color(hex: "#A8D2E8"), location: 0),
            .init(color: Color(hex: "#B9DBEC"), location: 0.55),
            .init(color: Color(hex: "#D7ECF4"), location: 1),
        ], startPoint: .top, endPoint: .bottom)
    }
}

/// One puffy cloud, drawn in a 100-wide box (it pokes a little above and below its frame).
struct CloudShape: Shape {
    private static let blobs: [(x: CGFloat, y: CGFloat, r: CGFloat)] = [(22, 30, 20), (44, 20, 24), (68, 24, 20), (84, 33, 15), (12, 36, 12)]

    func path(in rect: CGRect) -> Path {
        let k = rect.width / 100
        var p = Path()
        for b in Self.blobs {
            p.addEllipse(in: CGRect(x: rect.minX + (b.x - b.r) * k, y: rect.minY + (b.y - b.r) * k, width: 2 * b.r * k, height: 2 * b.r * k))
        }
        p.addRoundedRect(in: CGRect(x: rect.minX + 8 * k, y: rect.minY + 30 * k, width: 82 * k, height: 16 * k),
                         cornerSize: CGSize(width: 8 * k, height: 8 * k))
        return p
    }
}

/// A white cloud with a pale blue shadow underneath (no outline).
struct Cloud: View {
    let width: CGFloat
    var opacity: Double = 1

    var body: some View {
        ZStack(alignment: .topLeading) {
            CloudShape().fill(Color(hex: "#E3F0F6")).offset(y: 3 * width / 100)
            CloudShape().fill(Color.white)
        }
        .frame(width: width, height: width * 0.5)
        .opacity(opacity)
    }
}

/// Clouds placed on the 402 x 874 board: (x, y, width, opacity), in the design's numbers.
struct SkyClouds: View {
    let clouds: [(x: CGFloat, y: CGFloat, width: CGFloat, opacity: Double)]

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear.frame(width: OB.board.width, height: OB.board.height)
            ForEach(clouds.indices, id: \.self) { i in
                Cloud(width: clouds[i].width, opacity: clouds[i].opacity)
                    .at(clouds[i].x, clouds[i].y)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The title screen: clouds around the logo, and a bank of clouds under the Enter button.
    static let title: [(x: CGFloat, y: CGFloat, width: CGFloat, opacity: Double)] = [
        (-30, 46, 150, 1), (268, 30, 120, 0.95), (316, 262, 92, 0.9), (-26, 300, 96, 0.9), (150, 548, 86, 0.75),
        (300, 612, 110, 1), (-40, 662, 130, 1), (-20, 812, 170, 1), (150, 830, 150, 1), (290, 800, 160, 1),
    ]
}
