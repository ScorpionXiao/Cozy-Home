import SwiftUI
import UIKit

/// The title screen: the Cosy Home treehouse, four friends, and Enter.
/// Signing in to Firebase happens behind it; Enter wakes up as soon as that's done.
struct SplashView: View {
    @EnvironmentObject var store: HouseStore
    var onEnter: () -> Void

    /// Signing in failed (no internet, or Firebase isn't set up): show why, and offer to try again.
    private var failed: Bool { !store.ready && !store.status.hasPrefix("Starting") }

    var body: some View {
        // Blue sky and white clouds behind the title, from Rumik's "UI uploads ver.2" (Shannon, 17 Nov: only this).
        Artboard(background: .clear) {
            SkyClouds(clouds: SkyClouds.title)
            picture("ob_logo", height: 343).at(12, 145)
            picture("ob_char_bun", height: 111).at(153, 70)
            picture("ob_char_curly", height: 110).at(37, 439)
            picture("ob_char_wave", height: 135).at(264, 466)
            picture("ob_char_bob", height: 147).at(81, 518)

            if failed {
                Text(store.status)
                    .font(OB.text(14)).foregroundStyle(OB.soft)
                    .multilineTextAlignment(.center)
                    .box(42, 672, 317, 44)
                OBButton(title: "Try again", size: 38, radius: 32) {
                    Task { await store.start() }
                }
                .box(42, 725, 317, 87)
            } else {
                OBButton(title: "Enter", arrow: true, size: 44, radius: 32, enabled: store.ready) {
                    Haptics.light()
                    Sound.play("ui_enter")
                    onEnter()
                }
                    .box(42, 725, 317, 87)
            }
        }
        .background(SkyGradient().ignoresSafeArea())
        .accessibilityLabel("Treebrooke")
    }

    @ViewBuilder
    private func picture(_ name: String, height: CGFloat) -> some View {
        if let image = NodeFactory.image(named: name) {
            Image(uiImage: image).resizable()
                .frame(width: height * image.size.width / max(image.size.height, 1), height: height)
        }
    }
}

/// Everything between the title screen and your treehouse, following the onboarding design:
///
///     character creator → "Where should I live?" → build a treehouse (name it → invite code)
///                                                 → or join a friend (type their code)
///
/// The same screens open again from "My treehouses" to build or join another treehouse
/// (`canCancel`: the back button on the first screen then returns to the game).
struct OnboardingFlow: View {
    @EnvironmentObject var store: HouseStore

    enum Screen { case character, choose, name, ready, join, climbing }

    let canCancel: Bool
    var onFinish: () -> Void
    var onCancel: () -> Void

    @State private var screen: Screen
    // Build a treehouse
    @State private var houseName = ""
    @State private var nameError = ""
    @State private var ideaPage = 0
    // Join a friend
    @State private var code = ""
    @State private var lookup: HouseStore.HouseLookup?
    @State private var working = false
    @State private var climbingTo = ""
    @State private var builtIt = false
    @State private var toast: String?
    @FocusState private var typing: Bool

    private static let ideas = ["Acorn Hideout", "Honey Branch", "Sleepy Oak", "Willow Nest", "Pinecone Place",
                                "Sunny Burrow", "Lantern Loft", "Mossy Corner", "Pancake Perch"]

    init(start: Screen, canCancel: Bool = false, onFinish: @escaping () -> Void, onCancel: @escaping () -> Void = {}) {
        _screen = State(initialValue: start)
        self.canCancel = canCancel
        self.onFinish = onFinish
        self.onCancel = onCancel
    }

    private var me: AvatarLook { store.myLook ?? .preset(Characters.all[0].id) }
    private var maxPlayers: Int { GameConfig.defaultMaxPlayers }

    var body: some View {
        ZStack(alignment: .top) {
            Group {
                switch screen {
                case .character:
                    CharacterCreatorView(look: me, name: store.myLook == nil ? "" : store.myName,
                                         onBack: canCancel ? onCancel : nil) { look, name in
                        store.setNickname(name)
                        store.setLook(look)
                        // Someone who already lives in a treehouse just needed a character.
                        if !store.addingHouse, store.house != nil || store.loadingHouse {
                            onFinish()
                        } else {
                            go(.choose)
                        }
                    }
                case .choose: choose
                case .name: nameTree
                case .ready: ready
                case .join: join
                case .climbing: ClimbingView(look: me, treeName: climbingTo, empty: builtIt)
                }
            }
            .id(screen)
            .transition(.opacity)

            if let toast {
                OBToast(text: toast)
                    .padding(.top, 70)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .allowsHitTesting(false)
            }
        }
        .animation(.easeOut(duration: 0.25), value: screen)
        .animation(.easeOut(duration: 0.2), value: toast)
    }

    private func go(_ next: Screen) {
        typing = false
        screen = next
    }

    private func say(_ text: String) {
        toast = text
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            if toast == text { toast = nil }
        }
    }

    /// The short "Climbing up to…" moment, then into the treehouse.
    private func climb(to name: String) {
        climbingTo = name
        Sound.play("sfx_ladder")
        go(.climbing)
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_300_000_000)
            onFinish()
        }
    }

    // MARK: - Where should I live?

    private var choose: some View {
        Artboard {
            OBBackButton { canCancel ? onCancel() : go(.character) }.at(22, 48)

            TreeWindow(width: 282, height: 296, zoom: 0.92, sx: 34, sy: 44, degrees: 3) { EmptyView() }
                .at(98, 46)
            AvatarView(look: me, width: 150).at(6, 166)
            OBBubble(text: "Where should I live?").at(170, 304)

            Text("Hi \(store.myName) !")
                .font(OB.title(34)).foregroundStyle(OB.brown).lineLimit(1).minimumScaleFactor(0.6)
                .box(20, 372, 362, 40)
            Text("Start a treehouse, or move into a friend's.")
                .font(OB.text(17)).foregroundStyle(OB.soft)
                .box(0, 418, 402, 24)

            option(title: "Build a treehouse", sub: "Name it, then invite up to \(maxPlayers - 1) friends",
                   fill: OB.gold, titleColor: OB.butter, subColor: OB.white, goFill: OB.cream, degrees: -2.5) {
                houseName = ""
                nameError = ""
                go(.name)
            } icon: {
                if let image = NodeFactory.image(named: "c2s_kind_pod") {
                    Image(uiImage: image).resizable().scaledToFit().frame(width: 64, height: 64)
                }
            }
            .at(20, 470)

            option(title: "Join a friend", sub: "Use the house code they sent you",
                   fill: OB.cream, titleColor: OB.brown, subColor: OB.soft, goFill: OB.white, degrees: 2) {
                code = ""
                lookup = nil
                go(.join)
            } icon: {
                ZStack(alignment: .topLeading) {
                    Color.clear
                    friend("ob_char_curly", height: 58).offset(x: 0, y: 10)
                    friend("ob_char_wave", height: 56).offset(x: 30, y: 12)
                }
            }
            .at(20, 618)

            HStack(spacing: 8) {
                Image(systemName: "house").font(.system(size: 17, weight: .bold))
                Text("Every friend who moves in grows a new room.").font(OB.text(15))
            }
            .foregroundStyle(OB.soft)
            .box(0, 790, 402, 24)
        }
    }

    private func option<Icon: View>(title: String, sub: String, fill: Color, titleColor: Color, subColor: Color,
                                    goFill: Color, degrees: Double, action: @escaping () -> Void,
                                    @ViewBuilder icon: () -> Icon) -> some View {
        Button {
            Haptics.light()
            Sound.play("ui_card")
            action()
        } label: {
            HStack(spacing: 12) {
                icon()
                    .frame(width: 72, height: 72)
                    .background(OB.white)
                    .clipShape(RoundedRectangle(cornerRadius: 22))
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(OB.title(21, heavy: false)).foregroundStyle(titleColor).lineLimit(1)
                    Text(sub).font(OB.text(14)).foregroundStyle(subColor)
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.system(size: 15, weight: .heavy)).foregroundStyle(OB.brown)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(goFill))
            }
            .padding(.horizontal, 14)
            .frame(width: 362, height: 118)
            .background(RoundedRectangle(cornerRadius: 30).fill(fill))
            .rotationEffect(.degrees(degrees))
        }
        .buttonStyle(PressStyle())
    }

    @ViewBuilder
    private func friend(_ name: String, height: CGFloat) -> some View {
        if let image = NodeFactory.image(named: name) {
            Image(uiImage: image).resizable()
                .frame(width: height * image.size.width / max(image.size.height, 1), height: height)
        }
    }

    // MARK: - Name your treehouse

    private var nameTree: some View {
        let shown = houseName.trimmingCharacters(in: .whitespaces)
        let ideas: [String] = (0..<3).map { Self.ideas[(ideaPage * 3 + $0) % Self.ideas.count] }
        let fieldRing: Color = !nameError.isEmpty ? Color(hex: "#B4502A") : (typing ? OB.brown : Color.clear)
        return Artboard(lift: typing ? 236 : 0) {
            OBBackButton { go(.choose) }.at(22, 48)

            TreeWindow(empty: true, width: 322, height: 290, sx: 30, sy: 560, degrees: -2.5) {
                OBPlaque(title: shown.isEmpty ? "Your treehouse" : shown, sub: "Our tree", windowWidth: 322)
                OBTreeLabel(text: "Your peach pod", face: me).at(178, 240)
            }
            .at(42, 72)
            AvatarView(look: me, width: 112).at(4, 232)

            TiltCard(top: 388, height: 340, degrees: -4)
            Text("Name your treehouse")
                .font(OB.title(30)).foregroundStyle(OB.butter)
                .box(0, 410, 402, 36)
            Text("Everyone who moves in will see it.")
                .font(OB.text(16)).foregroundStyle(OB.white)
                .box(0, 452, 402, 22)

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    OBIcon(name: "edit", size: 24)
                    TextField("", text: $houseName, prompt: Text("e.g. Acorn Hideout").foregroundColor(Color(hex: "#D9BC8F")))
                        .font(OB.text(19, medium: true)).foregroundStyle(OB.brown)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .focused($typing)
                        .onSubmit { plant() }
                        .onChange(of: houseName) { _, new in
                            if new.count > 18 { houseName = String(new.prefix(18)) }
                            nameError = ""
                        }
                    Text("\(houseName.count)/18").font(OB.text(14)).foregroundStyle(OB.soft)
                }
                .padding(.leading, 26).padding(.trailing, 22)
                .frame(width: 310, height: 70)
                .background(Capsule().fill(OB.cream))
                .overlay(Capsule().strokeBorder(fieldRing, lineWidth: 2.5))

                Text(nameError)
                    .font(OB.text(15)).foregroundStyle(Color(hex: "#7A3414"))
                    .frame(height: 22).padding(.top, 6).padding(.leading, 18)
                Text("Need an idea?")
                    .font(OB.text(15)).foregroundStyle(OB.white)
                    .padding(.top, 6).padding(.bottom, 10).padding(.leading, 4)
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        chip(ideas[0])
                        chip(ideas[1])
                    }
                    HStack(spacing: 8) {
                        chip(ideas[2])
                        Button { Sound.play("ui_dice"); ideaPage += 1 } label: {
                            OBIcon(name: "dice", size: 22)
                                .frame(width: 40, height: 40)
                                .background(Circle().fill(OB.white))
                        }
                        .buttonStyle(PressStyle())
                        .accessibilityLabel("More ideas")
                    }
                }
            }
            .frame(width: 310, alignment: .leading)
            .at(46, 488)

            OBButton(title: working ? "Planting…" : "Plant it !", enabled: !working) { plant() }
                .box(30, 784, 342, 66)
        }
    }

    private func chip(_ idea: String) -> some View {
        Button {
            Haptics.selection()
            Sound.play("ui_pop")
            houseName = idea
            nameError = ""
        } label: {
            Text(idea).font(OB.text(15)).foregroundStyle(OB.brown)
                .padding(.horizontal, 15).frame(height: 40)
                .background(Capsule().fill(OB.white))
        }
        .buttonStyle(PressStyle())
    }

    private func plant() {
        let name = houseName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            nameError = "Give your treehouse a name first."
            typing = true
            return
        }
        guard !working else { return }
        typing = false
        working = true
        Sound.play("sfx_plant")
        Task { @MainActor in
            let planted = await store.createHouse(name: name)
            working = false
            if planted {
                Haptics.success()
                Sound.play("jg_planted")
                houseName = name
                builtIt = true
                go(.ready)
            } else {
                Haptics.error()
                Sound.play("ui_error")
                nameError = store.status
            }
        }
    }

    // MARK: - Your treehouse is planted!

    private var ready: some View {
        let houseCode = store.house?.id ?? "····"
        let name = store.house?.name ?? houseName
        let confetti: [(CGFloat, CGFloat, Color, Double)] = [
            (40, 112, OB.gold, 20), (70, 18, OB.green, -30), (330, 20, OB.butter, 35), (360, 120, OB.gold, -15),
            (24, 190, OB.butter, 50), (356, 230, OB.green, 15), (200, 16, OB.cream, 60), (350, 330, OB.butter, -40),
        ]
        return Artboard {
            ForEach(confetti.indices, id: \.self) { i in
                RoundedRectangle(cornerRadius: 3).fill(confetti[i].2)
                    .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(OB.brown, lineWidth: 1.5))
                    .frame(width: 14, height: 8)
                    .rotationEffect(.degrees(confetti[i].3))
                    .at(confetti[i].0, confetti[i].1)
            }
            Text("Your treehouse is planted !")
                .font(OB.title(27)).foregroundStyle(OB.brown)
                .box(0, 46, 402, 34)

            TreeWindow(empty: true, width: 322, height: 272, sx: 30, sy: 572, degrees: 2.5) {
                OBPlaque(title: name, sub: "Our tree · \(houseCode)", windowWidth: 322)
                OBTreeLabel(text: "Your peach pod", face: me).at(178, 222)
            }
            .at(42, 104)
            AvatarView(look: me, width: 110).hopping().at(2, 236)

            TiltCard(top: 398, height: 296, degrees: -4)
            Text("Invite your friends")
                .font(OB.title(28)).foregroundStyle(OB.butter)
                .box(0, 420, 402, 34)
            Text("Each friend who joins grows a new room.")
                .font(OB.text(16)).foregroundStyle(OB.white)
                .box(0, 460, 402, 22)

            OBCodeTiles(code: houseCode).frame(width: 310).at(46, 500)

            HStack(spacing: 10) {
                pill("Copy code", fill: OB.cream) {
                    UIPasteboard.general.string = houseCode
                    Haptics.light()
                    Sound.play("ui_copy")
                    say("Copied \(houseCode). Send it to a friend!")
                }
                pill("Copy invite", fill: OB.white) {
                    UIPasteboard.general.string = "Come live in my treehouse in Treebrooke! House code: \(houseCode)"
                    Haptics.light()
                    Sound.play("ui_copy")
                    say("Invite message copied. Paste it in any chat.")
                }
            }
            .frame(width: 310).at(46, 584)

            HStack(spacing: 8) {
                AvatarFace(look: me, size: 42)
                    .overlay(Circle().strokeBorder(OB.white, lineWidth: 2.5))
                ForEach(Array(["c2s_kind_acorn", "c2s_kind_mushroom", "c2s_kind_lantern"].prefix(maxPlayers - 1)), id: \.self) { kind in
                    emptySeat(kind)
                }
                Spacer(minLength: 0)
                Text("1 of \(maxPlayers) moved in").font(OB.text(15)).foregroundStyle(OB.white)
            }
            .frame(width: 310).at(46, 642)

            OBButton(title: "Climb in", arrow: true) { climb(to: name) }
                .box(30, 776, 342, 66)
        }
    }

    private func pill(_ title: String, fill: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(OB.text(16)).foregroundStyle(OB.brown)
                .frame(maxWidth: .infinity).frame(height: 48)
                .background(Capsule().fill(fill))
        }
        .buttonStyle(PressStyle())
    }

    /// A seat waiting for a friend: a faded little house with a "+".
    private func emptySeat(_ kind: String) -> some View {
        ZStack {
            Circle().fill(OB.white)
            if let image = NodeFactory.image(named: kind) {
                Image(uiImage: image).resizable().scaledToFit().frame(width: 34, height: 34).opacity(0.5).saturation(0.6)
            }
        }
        .frame(width: 42, height: 42)
        .overlay(alignment: .bottomTrailing) {
            Text("+").font(.system(size: 13, weight: .heavy, design: .rounded)).foregroundStyle(OB.butter)
                .frame(width: 18, height: 18)
                .background(Circle().fill(OB.brown))
                .offset(x: 5, y: 5)
        }
    }

    // MARK: - Join a friend

    /// The treehouse the typed code belongs to, once it's been found.
    private var foundHouse: House? {
        if case .some(.found(let house)) = lookup { return house }
        return nil
    }

    /// What went wrong with the typed code, if anything.
    private var joinProblem: (title: String, detail: String)? {
        switch lookup {
        case .some(.full(let house)):
            return ("This treehouse is full", "\(house.name) already has \(house.members.count) friends.")
        case .some(.notFound):
            return ("Can't find that treehouse", "Check the numbers, or ask for the code again.")
        case .some(.failed(let message)):
            return ("Something went wrong", message)
        case .some(.found), .none:
            return nil
        }
    }

    private var join: some View {
        let found = foundHouse
        let problem = joinProblem
        let isFull: Bool = { if case .some(.full) = lookup { return true } else { return false } }()
        let puzzledLine: String = isFull ? "Oh no, it’s full…" : "Hmm, where is it?"
        let bubbleLine: String = problem == nil ? "Which treehouse?" : puzzledLine
        let pose: AvatarLook.Variant = problem == nil ? .front : .thinking
        let hintLine: String = working ? "Looking for it…" : "Tap the boxes and type the 4 numbers."

        return Artboard(lift: typing ? 236 : 0) {
            OBBackButton { go(.choose) }.at(22, 48)

            if let found {
                TreeWindow(width: 322, height: 280, sx: 30, sy: 560, degrees: 2.5) {
                    OBPlaque(title: found.name, sub: "Our tree · \(found.id)", windowWidth: 322)
                    OBTreeLabel(text: found.members.contains(store.uid) ? "Your room" : "Room for you").at(196, 112)
                }
                .at(42, 72)
                AvatarView(look: me, width: 104).hopping().at(4, 244)
                OBBubble(text: "Come live with us!").at(124, 326)
            } else {
                TreeWindow(width: 282, height: 296, zoom: 0.92, sx: 34, sy: 44, degrees: 3) {
                    OBPlaque(title: "? ? ?", sub: "Whose tree?", windowWidth: 282)
                }
                .at(98, 46)
                AvatarView(look: me, width: 150, variant: pose).at(10, 186)
                OBBubble(text: bubbleLine).at(168, 304)
            }

            TiltCard(top: 392, height: 330, degrees: 4)
            Text("Enter your house code")
                .font(OB.title(30)).foregroundStyle(OB.butter)
                .box(0, 416, 402, 36)
            Text("Ask a friend in the treehouse for theirs.")
                .font(OB.text(16)).foregroundStyle(OB.white)
                .box(0, 458, 402, 22)

            codeBoxes(ok: found != nil, bad: problem != nil).at(46, 500)

            Group {
                if let found {
                    resultCard {
                        TreeCrop(width: 56, height: 56, zoom: 150.0 / 402.0, sx: 40 * 402.0 / 150.0, sy: 150 * 402.0 / 150.0)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(OB.gold, lineWidth: 2))
                    } title: { found.name } detail: { whoLivesHere(found) }
                } else if let problem {
                    resultCard {
                        Text("!").font(OB.title(24)).foregroundStyle(OB.white)
                            .frame(width: 40, height: 40)
                            .background(Circle().fill(OB.peach))
                    } title: { problem.title } detail: { problem.detail }
                } else {
                    Text(hintLine)
                        .font(OB.text(15)).foregroundStyle(OB.white)
                        .frame(width: 310, height: 30)
                }
            }
            .at(46, 586)

            Group {
                if let found {
                    OBButton(title: working ? "Moving in…" : "Move in", arrow: !working, enabled: !working) { moveIn(found) }
                } else if problem != nil {
                    OBButton(title: "Try again") { retry() }
                } else {
                    OBButton(title: "Check code", enabled: code.count == 4 && !working) { check() }
                }
            }
            .box(30, 766, 342, 66)

            if found != nil {
                Text("A new room grows on their tree for you.")
                    .font(OB.text(14)).foregroundStyle(OB.soft)
                    .box(0, 840, 402, 20)
            } else {
                Button {
                    houseName = ""
                    nameError = ""
                    go(.name)
                } label: {
                    Text("Plant my own treehouse instead").font(OB.text(16)).underline().foregroundStyle(OB.brown)
                }
                .buttonStyle(.plain)
                .box(0, 836, 402, 30)
            }
        }
    }

    /// Four boxes; an invisible text field on top of them takes the typing.
    private func codeBoxes(ok: Bool, bad: Bool) -> some View {
        let digits = Array(code)
        return HStack(spacing: 8) {
            ForEach(0..<4, id: \.self) { i in
                let current = typing && lookup == nil && i == min(digits.count, 3)
                let ring: Color = ok ? OB.green : (bad ? OB.peach : (current ? OB.brown : Color.clear))
                let fill: Color = (ok || bad) ? OB.white : OB.cream
                Text(i < digits.count ? String(digits[i]) : "")
                    .font(OB.title(30)).foregroundStyle(OB.brown).padding(.top, 4)
                    .frame(maxWidth: .infinity).frame(height: 64)
                    .background(RoundedRectangle(cornerRadius: 16).fill(fill))
                    .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(ring, lineWidth: 2.5))
            }
        }
        .frame(width: 310)
        // The real text field lies on the boxes with see-through text. It doesn't take taps
        // itself: tapping anywhere on the boxes gives it the keyboard.
        .background {
            TextField("", text: $code)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .focused($typing)
                .foregroundColor(.clear)
                .tint(.clear)
                .frame(width: 310, height: 64)
                .allowsHitTesting(false)
                .accessibilityLabel("House code")
                .onChange(of: code) { _, new in
                    let clean = String(new.filter(\.isNumber).prefix(4))
                    if clean != new { code = clean; return }
                    if !clean.isEmpty {
                        Haptics.selection()
                        Sound.play("ui_digit\(clean.count)")
                    }
                    lookup = nil
                    if clean.count == 4 { check() }
                }
        }
        .contentShape(Rectangle())
        .onTapGesture { typing = true }
        .onAppear {
            // Open the keyboard right away, once the screen has slid in.
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 450_000_000)
                if lookup == nil, code.isEmpty { typing = true }
            }
        }
    }

    private func resultCard<Icon: View>(@ViewBuilder icon: () -> Icon, title: () -> String, detail: () -> String) -> some View {
        HStack(spacing: 12) {
            icon()
            VStack(alignment: .leading, spacing: 2) {
                Text(title()).font(OB.title(19, heavy: false)).foregroundStyle(OB.brown).lineLimit(1)
                Text(detail()).font(OB.text(14)).foregroundStyle(OB.soft)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(width: 310, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22).fill(OB.white))
    }

    /// "Lisa & Jo live here · 2 of 3 spots"
    private func whoLivesHere(_ house: House) -> String {
        let names = house.members.map { house.name(of: $0) }
        let who: String
        switch names.count {
        case 0: who = "Nobody lives here yet"
        case 1: who = "\(names[0]) lives here"
        default: who = names.dropLast().joined(separator: ", ") + " & " + (names.last ?? "") + " live here"
        }
        return "\(who) · \(house.members.count) of \(house.maxPlayers) spots"
    }

    private func check() {
        guard code.count == 4, !working else { return }
        typing = false
        working = true
        let asked = code
        Task { @MainActor in
            let result = await store.lookUp(code: asked)
            working = false
            guard code == asked else { return }
            lookup = result
            if case .found = result {
                Haptics.success()
                Sound.play("ui_found")
            } else {
                Haptics.error()
                Sound.play("ui_error")
            }
        }
    }

    private func retry() {
        lookup = nil
        code = ""
        typing = true
    }

    private func moveIn(_ house: House) {
        guard !working else { return }
        working = true
        Task { @MainActor in
            let joined = await store.join(code: house.id)
            working = false
            if joined {
                Haptics.success()
                Sound.play("jg_movein")
                builtIt = false
                climb(to: house.name)
            } else {
                Haptics.error()
                Sound.play("ui_error")
                lookup = .failed(store.status)
            }
        }
    }
}
