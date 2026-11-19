import SwiftUI

/// Over the hut and its HUD: the serving tray (the sim's #reveal, z 52), taking a sip of what you made, and the note
/// modal (z 60). The basket that used to sit here is shelved for now (Shannon, 19 Nov).
struct CafeHutOverlay: View {
    @ObservedObject var hut: CafeHutModel
    @ObservedObject var model: CafeModel
    @EnvironmentObject var store: HouseStore

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let s = hut.serve { CafeServeTray(hut: hut, serve: s) }
            if let sip = hut.sipping {
                NookSipMoment(start: sip.start, item: .drink(sip.drink),
                              me: Characters.named(store.displayLook(of: store.uid).character)?.picture(.front))
            }
            if hut.noteEditing, let s = hut.serve {
                CafeNoteModal(note: s.note) { text in
                    hut.noteEditing = false
                    if let text { hut.setNote(text) }
                }
            }
        }
        .frame(width: 375, height: 812, alignment: .topLeading)
    }
}

/// The coins pill, holding still while a drink is served (the sim redraws it when the tray closes).
struct CafeHutCoins: View {
    @ObservedObject var hut: CafeHutModel
    @EnvironmentObject var store: HouseStore
    var body: some View { CafeCoins(coins: hut.shownCoins ?? store.wallet.coins) }
}

/// The woven basket at (12, 668), with how many things are in it; it bounces when one drops in.
struct CafeBasket: View {
    let count: Int
    let bounce: Date?
    let action: () -> Void
    var body: some View {
        let pic = CafeData.shared.sized("pc", "bag_basket")
        CafeClock(start: bounce, length: 0.36) { t in
            let s = t.isFinite ? Keys([(0, [1]), (0.5, [1.2]), (1, [1])]).at(Ease.easeOut(phase(t, 0.34)))[0] : 1
            ZStack {
                CafeImage(name: pic?.name ?? "cf_pc_bag_basket")
                    .frame(width: 60 / (pic?.aspect ?? 1.09), height: 60)
                    .shadow(color: Color(red: 60 / 255, green: 38 / 255, blue: 20 / 255).opacity(0.35), radius: 1, y: 3)
                if count > 0 {
                    Text("\(count)")
                        .font(CF.font(11)).foregroundStyle(CF.ink)
                        .padding(.horizontal, 5)
                        .frame(minWidth: 21, minHeight: 19)
                        .background(RoundedRectangle(cornerRadius: 6).fill(CF.cream))
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(CF.line, lineWidth: 2))
                        .fixedSize()
                        .frame(width: 54, height: 54, alignment: .bottomTrailing)
                        .offset(x: 8, y: 7)
                }
            }
            .frame(width: 54, height: 54)
            .scaleEffect(s)
        }
        .frame(width: 54, height: 54)
        .contentShape(Rectangle())
        .onTapGesture(perform: action)
        .accessibilityElement()
        .accessibilityLabel("Your bag, \(count) \(count == 1 ? "thing" : "things")")
        .accessibilityAddTraits(.isButton)
        .placed(12, 668, 54, 54)
    }

    static let centre = CGPoint(x: 39, y: 695)
}

// MARK: - The serving tray

private struct CafeServeTray: View {
    @ObservedObject var hut: CafeHutModel
    let serve: CafeHutModel.Serve
    @EnvironmentObject var store: HouseStore

    static let art = CGRect(x: 53, y: 312, width: 150, height: 200)     // SERVE.ax − 75, SERVE.ab − 200

    var body: some View {
        TimelineView(.animation(paused: !running(Date()))) { _ in
            content(Date())
        }
        .frame(width: 375, height: 812, alignment: .topLeading)
    }

    private func running(_ now: Date) -> Bool {
        if now.timeIntervalSince(serve.start) < 1.25 { return true }
        if let l = serve.leaving, now.timeIntervalSince(l) < 0.7 { return true }
        if let c = hut.closing, now.timeIntervalSince(c) < 0.3 { return true }
        return false
    }

    private func content(_ now: Date) -> some View {
        let t = now.timeIntervalSince(serve.start)
        let lt = serve.leaving.map { now.timeIntervalSince($0) }
        let keeping = lt != nil && !serve.giving
        let fadeOut = keeping ? 1 - phase(lt!, 0.26) : 1
        let close = hut.closing.map { 1 - Ease.easeIn(phase(now.timeIntervalSince($0), 0.22)) } ?? 1
        let tray = CafeData.shared.sized("dk", "f", "serve")
        let trayIn = Ease(0.3, 1.2, 0.5, 1)(phase(t, 0.45))
        let buttonsIn = Ease.ease(phase(t, 0.3, delay: 0.6))

        return ZStack(alignment: .topLeading) {
            Color(red: 45 / 255, green: 28 / 255, blue: 16 / 255).opacity(0.55)
                .opacity(Ease.ease(phase(t, 0.25)))
                .frame(width: 375, height: 812)
                .contentShape(Rectangle())
                .onTapGesture {}
            if serve.first {
                let x = phase(t, 0.45, delay: 0.5), e = Ease(0.3, 1.5, 0.5, 1)(x)
                Text("New recipe found!")
                    .font(CF.font(15)).foregroundStyle(CF.line)
                    .padding(.horizontal, 16).padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: "#F6D27A")).cafeDrop(3, CF.line.opacity(0.25)))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color(hex: "#C9952E"), lineWidth: 2.5))
                    .fixedSize()
                    .scaleEffect(0.85 + 0.15 * e)
                    .opacity(min(1, max(0, e)) * fadeOut)
                    .frame(width: 375, height: 40, alignment: .top)
                    .position(x: 187.5, y: 248 + 20)
            }
            if let tray {
                CafeImage(name: tray.name)
                    .frame(width: 312, height: 312 * tray.aspect)
                    .offset(y: 60 * (1 - trayIn))
                    .opacity(min(1, max(0, trayIn)) * fadeOut)
                    .placed(31.5, 424, 312, 312 * tray.aspect)
                    .allowsHitTesting(false)
            }
            drink(t, lt)
            card(t, lt)
            buttons
                .opacity(buttonsIn * fadeOut)
                .frame(width: 375, height: 52)
                .position(x: 187.5, y: 596 + 26)
        }
        .frame(width: 375, height: 812, alignment: .topLeading)
        .opacity(close)
    }

    /// The drink lifts off the mat onto the tray; Take a sip and Give lift it away.
    private func drink(_ t: Double, _ lt: Double?) -> some View {
        let a = Self.art, f = serve.from
        let dx = f.midX - a.midX, dy = f.maxY - a.maxY, sc = max(0.3, f.height / a.height)
        var v = Keys([(0, [dx, dy, sc, 1]), (0.55, [dx * 0.35, dy * 0.35 - 46, (sc + 1.06) / 2, 1]), (0.85, [0, -8, 1.03, 1]), (1, [0, 0, 1, 1])])
            .at(Ease(0.33, 0.1, 0.25, 1)(phase(t, 0.98, delay: 0.18)))
        if let lt {
            if serve.giving {
                let p = Ease.easeIn(phase(lt, 0.38, delay: 0.12))
                v = [0, -30 * p, 1 - 0.06 * p, 1 - p]
            } else {
                // Take a sip: it lifts a little and fades as the tray closes (the sip moment takes over)
                let p = Ease.easeIn(phase(lt, 0.3))
                v = [0, -20 * p, 1 + 0.04 * p, 1 - p]
            }
        }
        return CafeDrinkView(look: serve.drink.look, width: 150, height: 200)
            .scaleEffect(v[2])
            .offset(x: v[0], y: v[1])
            .opacity(v[3])
            .placed(a.minX, a.minY, a.width, a.height)
    }

    // MARK: The recipe card

    private func card(_ t: Double, _ lt: Double?) -> some View {
        let x = phase(t, 0.5, delay: 0.45), e = Ease(0.3, 1.4, 0.5, 1)(x)
        var op = min(1, max(0, e)), dx = 0.0, dy = -36 * (1 - e)
        if let lt {
            if serve.giving {
                let p = Ease.easeIn(phase(lt, 0.3))
                dx = -46 * p; dy = 10 * p; op = 1 - p
            } else {
                op = 1 - phase(lt, 0.26)
            }
        }
        let turn = -10 + 14 * e   // drops in turning from −10° to its 4°
        return RecipeCard(hut: hut, serve: serve, friends: friends)
            .rotationEffect(.degrees(serve.flipped ? -2 : turn))
            .scaleEffect(serve.flipped ? 1.1 : 1)
            .animation(.timingCurve(0.25, 0.1, 0.25, 1, duration: 0.55), value: serve.flipped)
            .offset(x: dx, y: dy)
            .opacity(op)
            .frame(width: 134, height: 248, alignment: .top)
            .position(x: 204 + 67, y: 318 + 124)
    }

    private var friends: [CafeFriend] { CafeFriend.all(store) }

    // MARK: Take a sip and Give (Shannon, 19 Nov: no Keep while the basket is shelved)

    private var buttons: some View {
        HStack(spacing: 14) {
            Button { hut.sip() } label: {
                Text("Take a sip")
                    .font(CF.font(17)).foregroundStyle(CF.ink)
                    .padding(.horizontal, 18)
                    .frame(minWidth: 116, minHeight: 46)
                    .background(Capsule().fill(CF.cream).cafeDrop(3, Color(red: 60 / 255, green: 38 / 255, blue: 20 / 255).opacity(0.35)))
                    .overlay(Capsule().strokeBorder(CF.line, lineWidth: 2.5))
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel("Take a sip")
            GiveButton(off: serve.flipped && serve.who == nil, ready: serve.flipped && serve.who != nil) {
                if serve.flipped && friends.isEmpty {
                    Sound.play("ui_warn")
                    hut.cafe?.say("Invite a friend to your treehouse, and you can give them drinks.")
                } else {
                    hut.give()
                }
            }
        }
    }
}

/// Someone in your treehouse you can give a drink to.
struct CafeFriend: Identifiable, Hashable {
    let id: String
    let name: String
    let picture: String?        // their character, facing you

    /// One player (a gift's giver), with their character's picture; the pretend friends of debug builds too.
    @MainActor static func of(_ uid: String, store: HouseStore) -> CafeFriend {
        let picture: String? = switch uid {
        case "debug-lisa": Characters.named("bun")?.picture(.front)
        case "debug-jo": Characters.named("curly")?.picture(.front)
        default: Characters.named(store.displayLook(of: uid).character)?.picture(.front)
        }
        return CafeFriend(id: uid, name: store.giftFriendName(uid), picture: picture)
    }

    /// Everyone in the treehouse but you.
    @MainActor static func all(_ store: HouseStore?) -> [CafeFriend] {
        guard let store else { return [] }
        var list = (store.house?.members ?? []).filter { $0 != store.uid && !$0.isEmpty }.map { uid in
            CafeFriend(id: uid, name: store.house?.name(of: uid) ?? "Friend",
                       picture: Characters.named(store.displayLook(of: uid).character)?.picture(.front))
        }
        #if DEBUG
        // Debug builds: launch with -cafeFakeFriends to try giving in a treehouse with nobody else in it.
        if list.isEmpty && ProcessInfo.processInfo.arguments.contains("-cafeFakeFriends") {
            list = [CafeFriend(id: "debug-lisa", name: "Lisa", picture: Characters.named("bun")?.picture(.front)),
                    CafeFriend(id: "debug-jo", name: "Jo", picture: Characters.named("curly")?.picture(.front))]
        }
        #endif
        return list
    }
}

/// A friend's round portrait: the top of their character picture (head and shoulders), or their initial.
struct CafeFace: View {
    let friend: CafeFriend
    var size: CGFloat = 46
    var fill: Color = CF.cream

    var body: some View {
        ZStack {
            Circle().fill(fill)
            if let picture = friend.picture {
                let px = UIImage(named: picture)?.size ?? CGSize(width: 458, height: 600)
                CafeImage(name: picture)
                    .frame(width: size, height: size * px.height / max(px.width, 1))
                    .frame(width: size, height: size, alignment: .top)
                    .clipShape(Circle())
            } else {
                Text(String(friend.name.prefix(1))).font(CF.font(size * 0.4)).foregroundStyle(CF.ink)
            }
        }
        .frame(width: size, height: size)
    }
}

/// Give: caramel with a cream ring, a gift and a glow; greyed while nobody is picked; it pulses once someone is.
private struct GiveButton: View {
    let off: Bool
    let ready: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            CafeLoop(paused: !ready) { clock in
                let p = clock.truncatingRemainder(dividingBy: 1.5) / 1.5
                let k = ready ? (p < 0.5 ? Ease.easeInOut(p / 0.5) : 1 - Ease.easeInOut((p - 0.5) / 0.5)) : 0
                HStack(spacing: 7) {
                    CafeGiftIcon().frame(width: 21, height: 21).padding(.leading, -4).opacity(off ? 0.6 : 1)
                    Text("Give")
                }
                .font(CF.font(17))
                .foregroundStyle(Color(hex: off ? "#FBEBD5" : "#FFF8EC"))
                .shadow(color: off ? .clear : Color(red: 60 / 255, green: 30 / 255, blue: 10 / 255).opacity(0.5), radius: 0, y: 1)
                .frame(minWidth: 136, minHeight: 46)
                .background(
                    Capsule().fill(LinearGradient(colors: off ? [Color(hex: "#C9A47F"), Color(hex: "#B08A66")] : [Color(hex: "#CF8B4E"), Color(hex: "#A9612C")],
                                                  startPoint: .top, endPoint: .bottom))
                )
                .overlay(Capsule().strokeBorder(Color(hex: off ? "#EBD7B8" : "#FFE3B5"), lineWidth: 3))
                .padding(2.5)
                .background(Capsule().fill(CF.line))
                .background(Capsule().fill(Color(red: 40 / 255, green: 20 / 255, blue: 8 / 255).opacity(off ? 0.4 : 0.5)).padding(-2).offset(y: 4))
                .shadow(color: off ? .clear : Color(red: 1, green: (196 + 4 * k) / 255, blue: (110 + 10 * k) / 255).opacity(0.55 + 0.2 * k),
                        radius: 11 + 4 * k)
                .scaleEffect(1 + 0.05 * k)
            }
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("Give")
    }
}

/// The handwritten recipe card; its back asks who it's for.
private struct RecipeCard: View {
    @ObservedObject var hut: CafeHutModel
    let serve: CafeHutModel.Serve
    let friends: [CafeFriend]

    var body: some View {
        ZStack {
            CardSide(isBack: false) { front }
            CardSide(isBack: true) { back.rotation3DEffect(.degrees(180), axis: (0, 1, 0)) }
        }
        .modifier(CardFlip(angle: serve.flipped ? 180 : 0))
        .animation(.timingCurve(0.4, 0.1, 0.25, 1, duration: 0.62), value: serve.flipped)
    }

    private func face(_ content: some View, padding: EdgeInsets) -> some View {
        content
            .padding(padding)
            .frame(width: 134)
            .frame(minHeight: 248, alignment: .top)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color(hex: "#FBF1DC")).cafeDrop(4, CF.line.opacity(0.25)))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color(hex: "#C9A77C"), lineWidth: 2))
            .overlay(alignment: .top) {
                Circle().fill(Color(hex: "#E8D3B0")).overlay(Circle().strokeBorder(Color(hex: "#C9A77C"), lineWidth: 1.5))
                    .frame(width: 8, height: 8).padding(.top, 6)
            }
    }

    private var front: some View {
        let d = serve.drink, adds = d.look.adds
        return face(VStack(spacing: 0) {
            Text(d.name).font(CF.note(17)).foregroundStyle(CF.ink).multilineTextAlignment(.center).lineSpacing(1)
            HStack(spacing: 2) {
                Text("\(d.secret ? "Secret recipe" : "Made by you") · ")
                GoldCoin().frame(width: 12, height: 12)
                Text("\(d.cost)")
            }
            .font(CF.font(10.5, .bold)).foregroundStyle(CF.soft)
            .padding(.top, 4)
            VStack(alignment: .leading, spacing: 3) {
                ForEach(Array(adds.prefix(6)), id: \.self) { k in
                    HStack(spacing: 6) {
                        if let ic = DK.icon(k) {
                            CafeImage(name: ic.name).aspectRatio(CGFloat(ic.w / ic.h), contentMode: .fit).frame(width: 20, height: 18)
                        }
                        Text(DK.ing(k).cardName).font(CF.note(13)).foregroundStyle(CF.ink).lineLimit(1)
                    }
                    .frame(height: 18)
                }
                if adds.count > 6 {
                    Text("+\(adds.count - 6) more").font(CF.note(11.5)).foregroundStyle(CF.soft).frame(height: 15)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 10)
            .overlay(alignment: .top) {
                Line().stroke(Color(hex: "#D8BE95"), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])).frame(height: 1.5)
            }
            .padding(.top, 7)
        }, padding: EdgeInsets(top: 18, leading: 10, bottom: 10, trailing: 10))
        .accessibilityElement(children: .combine)
    }

    private var back: some View {
        face(VStack(spacing: 10) {
            Spacer(minLength: 0)
            Text("Who's it for?").font(CF.note(16)).foregroundStyle(CF.ink)
            if friends.isEmpty {
                Text("No one else lives in your treehouse yet. Invite a friend, and you can make them one ♡")
                    .font(CF.note(12.5)).foregroundStyle(CF.soft).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                CafeClock(start: serve.shakeAt, length: 0.3) { t in
                    let x = t.isFinite ? phase(t, 0.28) : 1
                    let s = Keys([(0, [0]), (0.33, [-4]), (0.67, [4]), (1, [0])]).at(x)[0]
                    LazyVGrid(columns: [GridItem(.fixed(55), spacing: 8), GridItem(.fixed(55), spacing: 8)], spacing: 6) {
                        ForEach(friends) { f in friendFace(f) }
                    }
                    .frame(maxWidth: 118)
                    .offset(x: s)
                }
                noteLine
            }
            Spacer(minLength: 0)
        }, padding: EdgeInsets(top: 22, leading: 6, bottom: 14, trailing: 6))
        .frame(height: 248)
    }

    private func friendFace(_ f: CafeFriend) -> some View {
        let on = serve.who == f.id
        let name = f.name
        return Button { hut.pickFriend(f.id) } label: {
            VStack(spacing: 2) {
                CafeFace(friend: f, size: 46)
                .overlay(Circle().strokeBorder(Color(hex: on ? "#86B06A" : "#C9A77C"), lineWidth: 2.5))
                .background(Circle().stroke(Color(red: 134 / 255, green: 176 / 255, blue: 106 / 255).opacity(on ? 0.35 : 0), lineWidth: 6))
                .overlay(alignment: .bottomTrailing) { if on { Tick(size: 17).offset(x: 5, y: 3) } }
                .scaleEffect(on ? 1.06 : 1)
                .animation(.easeOut(duration: 0.2), value: on)
                Text(name).font(.custom("Chalkboard SE", size: 13).weight(on ? .bold : .regular)).foregroundStyle(CF.ink).lineLimit(1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
    }

    private var noteLine: some View {
        let has = !serve.note.isEmpty
        return CafeClock(start: serve.notePulseAt, length: 0.28) { t in
            let s = t.isFinite ? Keys([(0, [1]), (0.5, [1.08]), (1, [1])]).at(Ease.easeOut(phase(t, 0.26)))[0] : 1
            Button { Sound.play("ui_pop"); hut.noteEditing = true } label: {
                Text(has ? "✎ “\(serve.note)”" : "✎ Add a note")
                    .font(CF.note(13.5)).foregroundStyle(has ? CF.ink : CF.soft)
                    .lineLimit(1).truncationMode(.tail)
                    .padding(.horizontal, 3).padding(.top, 2).padding(.bottom, 1)
                    .overlay(alignment: .bottom) {
                        if has {
                            Rectangle().fill(Color(hex: "#E3CDA6")).frame(height: 1.5)
                        } else {
                            Line().stroke(Color(hex: "#C9A77C"), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])).frame(height: 1.5)
                        }
                    }
                    .frame(maxWidth: 116)
            }
            .buttonStyle(.plain)
            .scaleEffect(s)
            .accessibilityLabel(has ? "Note: \(serve.note)" : "Add a note")
        }
    }
}

/// Turns the card about its upright axis; past halfway its back shows.
private struct CardFlip: ViewModifier, Animatable {
    var angle: Double
    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }
    func body(content: Content) -> some View {
        content
            .rotation3DEffect(.degrees(angle), axis: (0, 1, 0), perspective: 248 / 700)
            .environment(\.cardBack, angle > 90)
    }
}

/// One side of the card: shown while the card faces that way.
private struct CardSide<Content: View>: View {
    let isBack: Bool
    @ViewBuilder let content: () -> Content
    @Environment(\.cardBack) private var showingBack
    var body: some View { content().opacity(isBack == showingBack ? 1 : 0) }
}

private struct CardBackKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    fileprivate var cardBack: Bool {
        get { self[CardBackKey.self] }
        set { self[CardBackKey.self] = newValue }
    }
}

/// A horizontal line (for dashed rules).
private struct Line: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return p
    }
}

// MARK: - The note modal

/// A lined paper card to write a note on (80 characters at most). `done(nil)`: cancelled; `done("")`: removed.
struct CafeNoteModal: View {
    let note: String
    let done: (String?) -> Void
    @State private var text = ""
    @State private var shown = false
    @State private var keyboardTop: CGFloat = 812     // board px
    @FocusState private var focused: Bool

    var body: some View {
        ZStack {
            Color(red: 45 / 255, green: 28 / 255, blue: 16 / 255).opacity(0.38)
                .contentShape(Rectangle())
                .onTapGesture { done(nil) }
            VStack(spacing: 14) {
                ZStack(alignment: .topLeading) {
                    paper
                    TextField("", text: $text, prompt: Text("Write your note…").foregroundStyle(CF.ink.opacity(0.42)), axis: .vertical)
                        .font(CF.note(21))
                        .foregroundStyle(CF.ink)
                        .lineSpacing(5)
                        .lineLimit(1...4)
                        .focused($focused)
                        .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 12)
                        .onChange(of: text) { _, t in if t.count > 80 { text = String(t.prefix(80)) } }
                        .accessibilityLabel("Your note")
                }
                .frame(width: 300, height: 196)
                .rotationEffect(.degrees(-1.5))
                HStack(spacing: 10) {
                    sbtn(note.isEmpty ? "Cancel" : "Remove", go: false) { done(note.isEmpty ? nil : "") }
                    sbtn("Save note", go: true) { done(text) }
                }
            }
            .scaleEffect(shown ? 1 : 0.85)
            .opacity(shown ? 1 : 0)
            // the box is centred, and moves up out of the keyboard's way
            .offset(y: -max(0, 406 + 125 - (keyboardTop - 14)))
            .animation(.easeOut(duration: 0.25), value: keyboardTop)
        }
        .frame(width: 375, height: 812)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
            guard let end = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
            let screen = UIScreen.main.bounds.size
            let k = min(screen.width / 375, screen.height / 812), top = (screen.height - 812 * k) / 2
            keyboardTop = end.minY >= screen.height ? 812 : (end.minY - top) / k
        }
        .onAppear {
            text = note
            withAnimation(.timingCurve(0.3, 1.5, 0.5, 1, duration: 0.28)) { shown = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { focused = true }
        }
    }

    private var paper: some View {
        RoundedRectangle(cornerRadius: 6)
            .fill(RadialGradient(colors: [Color(hex: "#F2DDB4"), Color(hex: "#E4C694")], center: UnitPoint(x: 0.3, y: 0.2), startRadius: 0, endRadius: 300))
            .overlay {
                Canvas { ctx, size in
                    var y = 14.0 + 33
                    while y < size.height {
                        ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1.5)), with: .color(Color(red: 138 / 255, green: 98 / 255, blue: 64 / 255).opacity(0.28)))
                        y += 34.5
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 6))
            }
            .overlay(RoundedRectangle(cornerRadius: 6).inset(by: 2).strokeBorder(CF.cream.opacity(0.35), lineWidth: 4))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(CF.soft, lineWidth: 1.5))
            .cafeDrop(8, Color(red: 60 / 255, green: 38 / 255, blue: 20 / 255).opacity(0.25))
    }

    private func sbtn(_ title: String, go: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(CF.font(14)).foregroundStyle(go ? .white : CF.ink)
                .padding(.horizontal, 18).frame(height: 36)
                .background(Capsule().fill(go ? CF.green : CF.cream).cafeDrop(2, CF.line.opacity(0.3)))
                .overlay(Capsule().strokeBorder(go ? CF.greenEdge : CF.line, lineWidth: 2))
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(title)
    }
}
