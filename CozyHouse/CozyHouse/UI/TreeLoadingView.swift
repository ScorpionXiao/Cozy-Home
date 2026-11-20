import CoreImage
import SwiftUI

// A loading screen for the jumps between places (Shannon, 19 Nov: "if we had a loading screen the jump wouldn't look as
// wonky"). Used when Give in the café takes you to a friend's room: the café slides away onto this, and it lifts off
// once their room and its gift nook are drawn.
//
// The game's own art: the treehouse, softly blurred behind a warm cream veil; you walking along (your character's side
// view, bobbing), with what you're carrying; where you're going; and a honey-wood progress bar with a leaf at its tip
// and the percentage. The bar runs quickly to about 60% and eases toward 85% while the place is getting ready, then
// fills to 100% once it is (HouseView sets `readyAt`), and the screen fades.

struct TreeLoading: Equatable {
    let title: String              // "Off to Ari's deck"
    let subtitle: String           // "with your orange juice"
    var item: CafeGiftItem? = nil
    let start: Date
    var readyAt: Date? = nil
    var leavingAt: Date? = nil

    /// How long it shows at the least, so it never just flashes.
    static let minimum = 1.0
    /// From ready: the bar fills (0.35 s), holds, then the screen fades (0.35 s).
    static let fill = 0.35, hold = 0.2, fade = 0.35
    /// It fades in over the café this fast (from tapping Give).
    static let appear = 0.3

    /// The bar, 0...1, at `now`.
    func progress(_ now: Date) -> Double {
        func before(_ t: Double) -> Double { 0.86 * (1 - exp(-t / 0.55)) }
        let t = now.timeIntervalSince(start)
        guard let r = readyAt else { return before(t) }
        let from = before(r.timeIntervalSince(start))
        let p = Ease(0.3, 0.1, 0.3, 1)(phase(now.timeIntervalSince(r), Self.fill))
        return from + (1 - from) * p
    }
}

/// The loading screen of a jump between places, drawn by the café and by the game alike (TravelOverlay): it fades in
/// over the café, and the game's copy carries on underneath once the café has gone, without a seam. Its own little
/// object, so showing it redraws only the overlay, not the whole game and café behind it (that held up its first
/// frames).
@MainActor
final class TravelModel: ObservableObject {
    static let shared = TravelModel()
    @Published var travel: TreeLoading?
}

/// The loading screen when there is one. Put it over a screen; only it watches TravelModel.
struct TravelOverlay: View {
    @ObservedObject private var model = TravelModel.shared
    var body: some View {
        if let l = model.travel { TreeLoadingView(loading: l).transition(.identity) }
    }
}

/// The loading screen's treehouse, blurred and veiled once, ahead of time (Shannon, 19 Nov: blurring the big picture
/// the moment the screen first showed held it up for a few frames). `prepare()` makes it in the background.
@MainActor
enum TreeLoadingBackdrop {
    static private(set) var image: UIImage?
    private static var started = false

    static func prepare() {
        guard !started else { return }
        started = true
        Task.detached(priority: .utility) {
            guard let tree = UIImage(named: "c2bg_tree"), let cg = tree.cgImage else { return }
            // a small copy is plenty once it's blurred
            let w = 400.0, h = w * Double(cg.height) / Double(cg.width)
            let ci = CIImage(cgImage: cg).transformed(by: CGAffineTransform(scaleX: w / Double(cg.width), y: h / Double(cg.height)))
            let blurred = ci.clampedToExtent().applyingGaussianBlur(sigma: 10).cropped(to: CGRect(x: 0, y: 0, width: w, height: h))
            guard let out = CIContext().createCGImage(blurred, from: blurred.extent) else { return }
            let image = UIImage(cgImage: out)
            await MainActor.run { TreeLoadingBackdrop.image = image }
        }
    }
}

struct TreeLoadingView: View {
    let loading: TreeLoading
    @EnvironmentObject var store: HouseStore
    /// It fades in from its first frame on screen (not from `start`, so a slow first frame can't make it jump).
    @State private var shownAt: Date?

    var body: some View {
        TimelineView(.animation) { ctx in
            content(ctx.date)
        }
        .onAppear { shownAt = Date() }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture {}
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(loading.title), loading")
    }

    private func content(_ now: Date) -> some View {
        let t = now.timeIntervalSince(loading.start)
        let p = loading.progress(now)
        let fadeOut = loading.leavingAt.map { 1 - Ease.easeIn(phase(now.timeIntervalSince($0), TreeLoading.fade)) } ?? 1
        let fadeIn = shownAt.map { Ease.ease(phase(now.timeIntervalSince($0), TreeLoading.appear)) } ?? 0
        let bob = sin(t * 2 * .pi / 0.55)
        return GeometryReader { geo in
            ZStack {
                // the treehouse, soft, behind a warm veil
                Group {
                    if let bg = TreeLoadingBackdrop.image {
                        Image(uiImage: bg).resizable().scaledToFill()
                    } else {
                        CafeImage(name: "c2bg_tree").scaledToFill().blur(radius: 9)
                    }
                }
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                    .overlay(LinearGradient(colors: [Color(hex: "#FFF6E6").opacity(0.5), Color(hex: "#F6DDB4").opacity(0.62)],
                                            startPoint: .top, endPoint: .bottom))
                // a soft cream glow behind the words and the bar, so they read over the tree
                Ellipse().fill(RadialGradient(colors: [Color(hex: "#FFF8EC").opacity(0.92), Color(hex: "#FFF8EC").opacity(0)],
                                              center: .center, startRadius: 0, endRadius: 210))
                    .frame(width: 440, height: 520)
                    .position(x: geo.size.width / 2, y: geo.size.height * 0.47)
                VStack(spacing: 0) {
                    walker(bob: bob, t: t)
                        .frame(height: 210)
                    Text(loading.title)
                        .font(CF.font(24)).foregroundStyle(CF.ink)
                        .padding(.top, 14)
                    Text(loading.subtitle)
                        .font(CF.font(14, .bold)).foregroundStyle(CF.soft)
                        .padding(.top, 2)
                    bar(p)
                        .padding(.top, 22)
                    Text("\(Int((p * 100).rounded()))%")
                        .font(CF.font(14)).monospacedDigit().foregroundStyle(CF.soft)
                        .padding(.top, 8)
                }
                .frame(width: geo.size.width)
                .position(x: geo.size.width / 2, y: geo.size.height * 0.47)
                .opacity(Ease.ease(phase(t, 0.2, delay: 0.1)))
            }
        }
        .opacity(fadeOut * fadeIn)
    }

    /// You, walking on the spot (a little bob and sway), and what you're carrying, a step ahead of you.
    private func walker(bob: Double, t: Double) -> some View {
        let look = store.displayLook(of: store.uid)
        let picture = look.preset != nil ? AvatarArt.image(look, .right) : AvatarArt.image(look)
        let aspect = picture.size.width / max(picture.size.height, 1)
        return HStack(alignment: .bottom, spacing: -6) {
            Image(uiImage: picture)
                .resizable()
                .frame(width: 150 * aspect, height: 150)
                .offset(y: -6 * abs(bob))
                .rotationEffect(.degrees(2.5 * bob), anchor: .bottom)
            if let item = loading.item {
                NookGiftArt(item: item, width: 58, height: 74, live: false)
                    .frame(width: 58, height: 74)
                    .offset(y: -34 - 5 * abs(sin(t * 2 * .pi / 0.55 + 0.4)))
            }
        }
        .background(alignment: .bottom) {
            Ellipse().fill(Color(red: 90 / 255, green: 61 / 255, blue: 41 / 255).opacity(0.18))
                .frame(width: 120, height: 14)
                .offset(y: 4)
        }
    }

    /// A honey-wood bar: cream track with the game's brown outline, a sage fill, a leaf at its tip.
    private func bar(_ p: Double) -> some View {
        let w: CGFloat = 250, h: CGFloat = 22
        let fillW = max(h, w * CGFloat(min(1, max(0, p))))
        return ZStack(alignment: .leading) {
            Capsule().fill(CF.cream)
            Capsule()
                .fill(LinearGradient(colors: [Color(hex: "#9CC57F"), CF.sage], startPoint: .top, endPoint: .bottom))
                .frame(width: fillW)
                .overlay(alignment: .top) {
                    Capsule().fill(Color.white.opacity(0.35)).frame(height: 5).padding(.horizontal, 6).padding(.top, 3)
                }
            Capsule().strokeBorder(CF.line, lineWidth: 2.5)
            Image(systemName: "leaf.fill")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(Color(hex: "#6E9A52"))
                .rotationEffect(.degrees(-30))
                .shadow(color: CF.cream, radius: 0, x: 1, y: 1)
                .offset(x: fillW - 13, y: -12)
        }
        .frame(width: w, height: h)
        .shadow(color: Color(red: 90 / 255, green: 61 / 255, blue: 41 / 255).opacity(0.25), radius: 0, y: 3)
    }
}
