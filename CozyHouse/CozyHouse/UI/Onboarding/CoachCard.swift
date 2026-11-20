import SwiftUI
import UIKit

/// The first-steps guide: a small card that walks a new player through three steps in their treehouse, each with
/// the thing to tap spotlit (see Spotlight.swift and HouseView.coach). Since 16 Nov (Shannon) a new player starts
/// inside their own room, already furnished with the starter layout; the guide waits for a first tap on the screen
/// (coach step 0), then:
///
///     1  Make it yours                    the Shop → tap a piece → it's tried in your room → ✓ buys it (+20 coins)
///     2  Shared spaces are for everyone   back to the tree → the big deck (anyone can decorate it)
///     3  You can decorate here too!       "Got it" closes the guide
///
/// `step` here is the card's position, 0-2. Inviting friends is on the empty rooms' "Invite a friend" pills.
/// Where the guide is up to is kept in HouseStore.coachStep (saved on the phone, per treehouse).
struct CoachCard: View {
    let step: Int
    let title: String
    let detail: String
    var button: String? = nil
    var onButton: () -> Void = {}

    private let ink = TH.brown

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { i in
                    Capsule()
                        .fill((i < step ? TH.sage : (i == step ? TH.brown : TH.off)))
                        .frame(width: 22, height: 6)
                }
                Text("STEP \(min(step, 2) + 1) OF 3")
                    .font(OB.title(10.5)).kerning(0.8)
                    .foregroundStyle(TH.soft)
            }
            Text(title)
                .font(OB.title(16))
                .padding(.top, 5).padding(.bottom, 2)
            Text(detail)
                .font(OB.text(13))
                .foregroundStyle(TH.brown)
                .fixedSize(horizontal: false, vertical: true)
            if let button {
                Button(action: onButton) {
                    Text(button)
                        .font(OB.title(14))
                        .foregroundStyle(TH.butter)
                        .padding(.horizontal, 16).frame(height: 38)
                        .background(RoundedRectangle(cornerRadius: 14).fill(TH.brown).shadow(color: TH.shadow, radius: 6, y: 3))
                }
                .buttonStyle(.plain)
                .padding(.top, 9)
            }
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 13)
        // as wide as its words need, no wider (Shannon, 16 Nov: a short step shouldn't have a long box)
        .frame(maxWidth: 320, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20).fill(TH.card).shadow(color: TH.shadow, radius: 6, y: 3))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(TH.honey, lineWidth: 2))
        .accessibilityElement(children: .combine)
    }
}

/// "Invite friends": who lives here, the open spots, and the house code to copy.
/// Opens from the guide and from an empty room on the tree.
struct InviteSheet: View {
    @EnvironmentObject var store: HouseStore
    var onCopied: () -> Void

    var body: some View {
        if let house = store.house {
            VStack(alignment: .leading, spacing: 0) {
                Text("Invite friends")
                    .font(OB.title(24))
                Text("Up to \(house.maxPlayers) people share a treehouse. Each friend who moves in grows a new room on the tree.")
                    .font(OB.text(14))
                    .foregroundStyle(TH.soft)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 3)

                HStack(spacing: 8) {
                    ForEach(0..<max(house.maxPlayers, house.members.count), id: \.self) { i in
                        spot(i < house.members.count ? house.members[i] : nil, house: house)
                    }
                }
                .padding(.top, 16).padding(.bottom, 6)

                HStack(spacing: 8) {
                    ForEach(Array(house.id.enumerated()), id: \.offset) { pair in
                        Text(String(pair.element))
                            .font(OB.title(26)).padding(.top, 3)
                            .frame(maxWidth: .infinity).frame(height: 54)
                            .background(RoundedRectangle(cornerRadius: 16).fill(TH.card))
                    }
                }
                .padding(.top, 12).padding(.bottom, 16)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("House code \(house.id.map(String.init).joined(separator: " "))")

                Button {
                    UIPasteboard.general.string = house.id
                    Haptics.light()
                    Sound.play("ui_copy")
                    store.status = "Code \(house.id) copied. Send it to a friend!"
                    onCopied()
                } label: {
                    THButtonLabel(title: "Copy house code", size: 20, height: 52, full: true)
                }
                .buttonStyle(PressStyle())
                ShareLink(item: "Come live in my treehouse in Treebrooke! House code: \(house.id)") {
                    Text("Send an invite message")
                        .font(OB.text(15)).underline()
                        .foregroundStyle(TH.brown)
                        .frame(maxWidth: .infinity).frame(height: 40)
                }
                .padding(.top, 6)
                Spacer(minLength: 0)
            }
            .foregroundStyle(TH.brown)
            .padding(.horizontal, 24).padding(.top, 30)
            .presentationDetents([.height(440)])
            .presentationDragIndicator(.visible)
            .presentationBackground(TH.panel)
        }
    }

    @ViewBuilder
    private func spot(_ member: String?, house: House) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14)
        if let member {
            VStack(spacing: 1) {
                AvatarFace(look: store.displayLook(of: member), size: 30)
                Text(member == store.uid ? "you" : house.name(of: member))
                    .font(OB.text(10.5)).lineLimit(1)
            }
            .frame(maxWidth: .infinity).frame(height: 56)
            .background(shape.fill(TH.card))
            .overlay(shape.strokeBorder(TH.honey, lineWidth: 2))
        } else {
            Text("open")
                .font(OB.text(12.5))
                .foregroundStyle(TH.soft)
                .frame(maxWidth: .infinity).frame(height: 56)
                .overlay(shape.strokeBorder(TH.honey, style: StrokeStyle(lineWidth: 2, dash: [5])))
        }
    }
}
