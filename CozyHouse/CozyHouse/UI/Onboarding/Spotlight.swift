import SwiftUI

// The first-steps spotlight (Shannon, 14 Nov): like a game's tutorial, the whole screen dims except the one thing
// the player should tap next (their room on the tree, Decorate, the Store tab...). Taps anywhere else do nothing.
//
// Views mark what can be spotlit with `.spotlightTarget("id")`; HouseView reads every marked frame through
// SpotlightKey and puts a SpotlightOverlay over the screen with a hole around the current target.

struct SpotlightKey: PreferenceKey {
    static var defaultValue: [String: Anchor<CGRect>] = [:]
    static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

extension View {
    /// Lets the first-steps guide spotlight this view by its id.
    func spotlightTarget(_ id: String) -> some View {
        anchorPreference(key: SpotlightKey.self, value: .bounds) { [id: $0] }
    }
}

/// The whole screen with a rounded hole cut out (drawn and hit-tested with the even-odd rule).
struct SpotlightHole: Shape {
    var hole: CGRect
    var radius: CGFloat = 18
    var extra: [CGRect] = []        // more holes (for taps only: see SpotlightOverlay.passThrough)

    func path(in rect: CGRect) -> Path {
        var path = Path(rect.insetBy(dx: -400, dy: -400))
        path.addRoundedRect(in: hole, cornerSize: CGSize(width: radius, height: radius))
        for r in extra { path.addRoundedRect(in: r, cornerSize: CGSize(width: radius, height: radius)) }
        return path
    }
}

/// Dims everything but `hole` (in this view's coordinates) and blocks taps outside it. The card goes below the
/// hole when the hole is in the top half of the screen, above it otherwise.
struct SpotlightOverlay<Card: View>: View {
    let hole: CGRect
    /// Stay tappable though dimmed (the back button: Shannon, 16 Nov, couldn't go back during the guide).
    var passThrough: [CGRect] = []
    @ViewBuilder var card: Card

    @State private var pulse = false

    var body: some View {
        GeometryReader { geo in
            let r = hole.insetBy(dx: -8, dy: -8)
            let below = r.midY < geo.size.height * 0.5
            ZStack(alignment: .topLeading) {
                SpotlightHole(hole: r)
                    .fill(Color(hex: "#1E140C").opacity(0.6), style: FillStyle(eoFill: true))
                    .contentShape(SpotlightHole(hole: r, extra: passThrough), eoFill: true)
                    .onTapGesture { }                       // swallow taps outside the hole
                    .accessibilityHidden(true)

                RoundedRectangle(cornerRadius: 18)
                    .strokeBorder(Color(hex: "#FFE38A"), lineWidth: 3)
                    .frame(width: r.width, height: r.height)
                    .scaleEffect(pulse ? 1.07 : 1)
                    .opacity(pulse ? 0.25 : 1)
                    .position(x: r.midX, y: r.midY)
                    .allowsHitTesting(false)

                // The card sits on the side of the screen its target is on (it's only as wide as its words).
                let side: Alignment = r.midX > geo.size.width * 0.62 ? .trailing
                    : (r.midX < geo.size.width * 0.38 ? .leading : .center)
                VStack(spacing: 0) {
                    if below {
                        Color.clear.frame(height: r.maxY + 14)
                        card.frame(maxWidth: .infinity, alignment: side)
                        Spacer(minLength: 0)
                    } else {
                        Spacer(minLength: 0)
                        card.frame(maxWidth: .infinity, alignment: side)
                        Color.clear.frame(height: max(geo.size.height - r.minY + 14, 0))
                    }
                }
                .padding(.horizontal, 12)
                .frame(width: geo.size.width, height: geo.size.height)
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: false)) { pulse = true }
        }
    }
}
