import SwiftUI

/// The character creator from the onboarding design: your character on a card at the top
/// (tap the name to change it, the dice for a random look), and a panel with five tabs below:
/// skin, hair (with three hair colours), expression, clothes and accessories.
///
/// It only edits a copy; `onDone` hands back the finished look and name.
struct CharacterCreatorView: View {
    @State private var look: AvatarLook
    @State private var name: String
    @State private var tab = Tab.hair
    @State private var editingName = false
    @State private var hint: String?
    @FocusState private var nameFocused: Bool
    private let onBack: (() -> Void)?
    private let onDone: (AvatarLook, String) -> Void

    enum Tab: String, CaseIterable, Identifiable {
        case skin, hair, face, clothes, acc
        var id: String { rawValue }
        var label: String {
            switch self {
            case .skin: return "Skin"
            case .hair: return "Hair"
            case .face: return "Expression"
            case .clothes: return "Clothes"
            case .acc: return "Accessories"
            }
        }
    }

    init(look: AvatarLook, name: String, onBack: (() -> Void)? = nil, onDone: @escaping (AvatarLook, String) -> Void) {
        _look = State(initialValue: look)
        _name = State(initialValue: name)
        self.onBack = onBack
        self.onDone = onDone
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        Artboard(background: .clear) {
            // The two turned cards behind the character.
            RoundedRectangle(cornerRadius: 34).fill(OB.gold)
                .frame(width: 392, height: 462).rotationEffect(.degrees(-5)).at(2, -8)
            RoundedRectangle(cornerRadius: 30).fill(OB.paper)
                .overlay(RoundedRectangle(cornerRadius: 30).strokeBorder(OB.gold, lineWidth: 2))
                .frame(width: 386, height: 468).rotationEffect(.degrees(3.5)).at(12, -18)

            AvatarView(look: look, width: 278)
                .frame(width: OB.board.width, alignment: .center)
                .at(0, 112)
                .allowsHitTesting(false)

            if let onBack {
                OBBackButton(action: onBack).at(22, 48)
            }
            nameRow.box(96, 44, 210, 46)

            Button { Haptics.light(); Sound.play("ui_dice"); look = .random() } label: { OBIcon(name: "dice", size: 38) }
                .buttonStyle(PressStyle())
                .accessibilityLabel("Random look")
                .box(326, 100, 44, 44)

            if tab == .hair {
                VStack(spacing: 10) {
                    ForEach(AvatarLook.hairColors.indices, id: \.self) { i in
                        Button { Haptics.selection(); Sound.play("ui_pop"); look.hairColor = i } label: {
                            Circle().fill(Color(hex: AvatarLook.hairColors[i].hex))
                                .frame(width: 26, height: 26)
                                .overlay(Circle().strokeBorder(OB.paper, lineWidth: 2).padding(-2))
                                .overlay(Circle().strokeBorder(look.hairColor == i ? OB.gold : .clear, lineWidth: 2.5).padding(-5))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(AvatarLook.hairColors[i].name) hair")
                    }
                }
                .at(34, 300)
            }

            panel.at(2, 450)

            if let hint {
                OBToast(text: hint)
                    .frame(width: OB.board.width)
                    .at(0, 100)
                    .transition(.opacity)
                    .allowsHitTesting(false)
            }
        }
        .animation(.easeOut(duration: 0.2), value: hint)
        // Blue sky behind the cards; the panel's cream carries on below the board on taller phones.
        .background {
            ZStack(alignment: .bottom) {
                SkyGradient()
                OB.cream.frame(height: 160)
            }
            .ignoresSafeArea()
        }
    }

    // MARK: Name

    @ViewBuilder
    private var nameRow: some View {
        if editingName {
            HStack(spacing: 6) {
                TextField("Name", text: $name)
                    .font(OB.title(30, heavy: false))
                    .foregroundStyle(Color(hex: "#A16A3A"))
                    .multilineTextAlignment(.center)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .focused($nameFocused)
                    .onSubmit { saveName() }
                    .onChange(of: name) { _, new in
                        if new.count > 12 { name = String(new.prefix(12)) }
                    }
                    .overlay(alignment: .bottom) { Rectangle().fill(OB.gold).frame(height: 2.5) }
                Button { saveName() } label: {
                    Image(systemName: "checkmark").font(.system(size: 18, weight: .heavy)).foregroundStyle(OB.brown)
                        .frame(width: 30, height: 40)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Save name")
            }
        } else {
            Button {
                Sound.play("ui_tab")
                editingName = true
                nameFocused = true
            } label: {
                HStack(spacing: 10) {
                    Text(trimmedName.isEmpty ? "Name me" : trimmedName)
                        .font(OB.title(34, heavy: false))
                        .foregroundStyle(Color(hex: "#A16A3A").opacity(trimmedName.isEmpty ? 0.55 : 1))
                        .lineLimit(1).minimumScaleFactor(0.6)
                    OBIcon(name: "edit", size: 22)
                }
                .padding(.leading, 26)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Edit name")
        }
    }

    @discardableResult
    private func saveName() -> Bool {
        name = String(trimmedName.prefix(12))
        guard !name.isEmpty else {
            say("Give your character a name first.")
            editingName = true
            nameFocused = true
            return false
        }
        editingName = false
        nameFocused = false
        return true
    }

    private func say(_ text: String) {
        hint = text
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            if hint == text { hint = nil }
        }
    }

    // MARK: Panel

    private var panel: some View {
        let tabX: [CGFloat] = [47, 122, 201, 279, 360]
        return ZStack(alignment: .topLeading) {
            OB.cream.frame(width: 398, height: 424)

            OB.gold.opacity(0.92).frame(width: 398, height: 76)
            ForEach(Array(Tab.allCases.enumerated()), id: \.element.id) { pair in
                let on = tab == pair.element
                Button { Haptics.selection(); Sound.play("ui_tab"); tab = pair.element } label: {
                    OBIcon(name: pair.element.rawValue, size: 38, color: on ? OB.brown : OB.butter)
                        .frame(width: 66, height: 51)
                        .background(RoundedRectangle(cornerRadius: 13).fill(on ? OB.cream : .clear))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(pair.element.label)
                .at(tabX[pair.offset] - 35, 15)
            }

            ScrollView(showsIndicators: false) {
                choices
                    .padding(.leading, 28).padding(.top, 7).padding(.bottom, 14)
                    .frame(width: 398, alignment: .leading)
            }
            .frame(width: 398, height: 226)
            .at(0, 96)

            OBButton(title: "That‘s me !", size: 34) { finish() }
                .box(28, 333, 352, 66)
        }
        .frame(width: 398, height: 424, alignment: .topLeading)
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30))
    }

    private func finish() {
        guard saveName() else { return }
        Haptics.success()
        Sound.play("ui_confirm")
        onDone(look, name)
    }

    @ViewBuilder
    private var choices: some View {
        switch tab {
        case .skin:
            grid(AvatarLook.skins.count) { i in
                tile(AvatarLook.skins[i].name, on: look.skin == i, action: { look.skin = i }) {
                    Circle().fill(Color(hex: AvatarLook.skins[i].hex)).frame(width: 40, height: 40)
                        .overlay(Circle().strokeBorder(Color(hex: "#785032").opacity(0.18), lineWidth: 2))
                }
            }
        case .hair:
            grid(AvatarLook.hairs.count) { i in
                tile(AvatarLook.hairs[i], on: look.hair == i, action: { look.hair = i }) {
                    picture("ob_th_hair_\(i)_\(look.hairColor)", 60, 54)
                }
            }
        case .face:
            VStack(alignment: .leading, spacing: 0) {
                sectionTitle("Eyes")
                grid(AvatarLook.eyeNames.count, small: true) { i in
                    tile("\(AvatarLook.eyeNames[i]) eyes", on: look.eyes == i, small: true, action: { look.eyes = i }) {
                        picture("ob_th_eyes_\(i + 1)", 48, 24)
                    }
                }
                sectionTitle("Mouth").padding(.top, 22)
                grid(AvatarLook.mouthNames.count, small: true) { i in
                    tile("\(AvatarLook.mouthNames[i]) mouth", on: look.mouth == i, small: true, action: { look.mouth = i }) {
                        picture("ob_th_mouth_\(i + 1)", 34, 24)
                    }
                }
            }
        case .clothes:
            grid(AvatarLook.outfits.count) { i in
                tile(AvatarLook.outfits[i], on: look.outfit == i, action: { look.outfit = i }) {
                    picture("ob_outfit_\(i + 1)", 62, 58)
                }
            }
        case .acc:
            grid(AvatarLook.accessories.count) { i in
                tile(AvatarLook.accessories[i], on: look.accs.contains(i), action: { toggleAccessory(i) }) {
                    picture("ob_acc_\(i + 1)", 58, 50)
                }
            }
        }
    }

    private func toggleAccessory(_ i: Int) {
        if look.accs.contains(i) {
            look.accs.removeAll { $0 == i }
        } else {
            look.accs.append(i)
        }
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text).font(OB.title(18, heavy: false)).foregroundStyle(OB.brown)
            .padding(.leading, 2).padding(.top, 2).padding(.bottom, 10)
    }

    /// Four big tiles across, or five small ones (eyes and mouths).
    private func grid<Cell: View>(_ count: Int, small: Bool = false, @ViewBuilder cell: @escaping (Int) -> Cell) -> some View {
        let columns = small
            ? Array(repeating: GridItem(.fixed(62), spacing: 10), count: 5)
            : Array(repeating: GridItem(.fixed(77), spacing: 13), count: 4)
        return LazyVGrid(columns: columns, alignment: .leading, spacing: small ? 12 : 24) {
            ForEach(0..<count, id: \.self) { i in cell(i) }
        }
    }

    private func tile<Inside: View>(_ label: String, on: Bool, small: Bool = false, action: @escaping () -> Void,
                                    @ViewBuilder inside: () -> Inside) -> some View {
        let radius: CGFloat = small ? 16 : 18
        return Button {
            Haptics.selection()
            Sound.play("ui_pop")
            action()
        } label: {
            inside()
                .frame(width: small ? 62 : 77, height: small ? 58 : 69)
                .background(RoundedRectangle(cornerRadius: radius).fill(OB.white))
                .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(on ? OB.gold : .clear, lineWidth: 3))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// A thumbnail, never bigger than (maxWidth, maxHeight) and never scaled up past its own size.
    @ViewBuilder
    private func picture(_ name: String, _ maxWidth: CGFloat, _ maxHeight: CGFloat) -> some View {
        if let image = NodeFactory.image(named: name) {
            let fit = min(maxWidth / max(image.size.width, 1), maxHeight / max(image.size.height, 1))
            Image(uiImage: image).resizable()
                .frame(width: image.size.width * fit, height: image.size.height * fit)
        }
    }
}
