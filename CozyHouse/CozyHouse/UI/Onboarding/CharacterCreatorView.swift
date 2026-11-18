import SwiftUI

/// "Who are you?": pick one of the five ready-made characters (Shannon, 14 Nov: the old creator with its five tabs
/// was too fiddly, and layered characters looked wrong walking away or sideways). Your character stands on a card
/// at the top (tap the name to change it, the dice picks one at random), the five wait below, then "That's me !".
///
/// Each character has front, back and side pictures (Config/Characters.swift). `onDone` hands back the look and name.
struct CharacterCreatorView: View {
    @State private var look: AvatarLook
    @State private var name: String
    @State private var editingName = false
    @State private var hint: String?
    @FocusState private var nameFocused: Bool
    private let onBack: (() -> Void)?
    private let onDone: (AvatarLook, String) -> Void

    init(look: AvatarLook, name: String, onBack: (() -> Void)? = nil, onDone: @escaping (AvatarLook, String) -> Void) {
        // Characters made with the old creator start on the first of the five.
        _look = State(initialValue: look.preset != nil ? look : .preset(Characters.all[0].id))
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
                .id(look.character)
                .transition(.scale(scale: 0.9).combined(with: .opacity))

            if let onBack {
                OBBackButton(action: onBack).at(22, 48)
            }
            nameRow.box(96, 44, 210, 46)

            Button {
                Haptics.selection()
                Sound.play("ui_dice")
                let others = Characters.all.filter { $0.id != look.character }
                if let next = others.randomElement() { look = .preset(next.id) }
            } label: { OBIcon(name: "dice", size: 38) }
                .buttonStyle(PressStyle())
                .accessibilityLabel("Random character")
                .box(326, 100, 44, 44)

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
        .animation(.spring(duration: 0.3), value: look)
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
        ZStack(alignment: .topLeading) {
            OB.cream.frame(width: 398, height: 424)

            OB.gold.opacity(0.92).frame(width: 398, height: 76)
            Text("Who are you?")
                .font(OB.title(28, heavy: false))
                .foregroundStyle(OB.brown)
                .frame(width: 398, height: 76)

            HStack(spacing: 8) {
                ForEach(Characters.all) { character in
                    tile(character)
                }
            }
            .frame(width: 398)
            .at(0, 112)

            Text("You can change this later in your tree's settings.")
                .font(OB.text(14))
                .foregroundStyle(OB.soft)
                .frame(width: 398)
                .at(0, 268)

            OBButton(title: "That‘s me !", size: 34) { finish() }
                .box(28, 333, 352, 66)
        }
        .frame(width: 398, height: 424, alignment: .topLeading)
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30))
    }

    private func tile(_ character: PlayerCharacter) -> some View {
        let on = look.character == character.id
        return Button { Haptics.selection(); Sound.play("ui_tab"); look = .preset(character.id) } label: {
            VStack(spacing: 4) {
                if let image = NodeFactory.image(named: character.picture(.front)) {
                    Image(uiImage: image).resizable().scaledToFit()
                        .frame(height: 92)
                }
                Text(character.name)
                    .font(OB.text(12))
                    .foregroundStyle(OB.brown)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            .padding(.top, 8).padding(.bottom, 6)
            .frame(width: 70, height: 128)
            .background(RoundedRectangle(cornerRadius: 18).fill(OB.white))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(on ? OB.gold : .clear, lineWidth: 3))
            .scaleEffect(on ? 1.05 : 1)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(character.name)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func finish() {
        guard saveName() else { return }
        Haptics.success()
        Sound.play("ui_confirm")
        onDone(look, name)
    }
}
