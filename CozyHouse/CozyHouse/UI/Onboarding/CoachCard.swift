import SwiftUI
import UIKit

/// The first-steps guide from the onboarding design: a small card that walks a new player
/// through three steps in their treehouse, then says goodbye.
///
///     1  Make your empty room cozy     (place a piece from the welcome gift, tap Done: +20 coins)
///     2  Pick something at the Store   (the design has "do a chore" here; chores aren't built yet)
///     3  Invite your friends           (copy the house code)
///
/// Where the guide is up to is kept in HouseStore.coachStep (saved on the phone, per treehouse).
/// HouseView moves it forward (see `HouseView.updateCoach`); this view only shows it.
struct CoachCard: View {
    @EnvironmentObject var store: HouseStore
    let decorating: Bool
    var onOpenStore: () -> Void
    var onInvite: () -> Void

    private let ink = Color(hex: "#3B3D40")

    var body: some View {
        if let step = store.coachStep {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    ForEach(0..<3, id: \.self) { i in
                        Capsule()
                            .fill(Color(hex: i < step ? "#7FA36B" : (i == step ? "#E9763D" : "#E8DCC8")))
                            .frame(width: 22, height: 6)
                    }
                    Text(step < 3 ? "STEP \(step + 1) OF 3" : "DONE")
                        .font(.system(size: 10.5, weight: .heavy, design: .rounded)).kerning(0.8)
                        .foregroundStyle(Color(hex: "#8A6A4E"))
                }
                Text(title(step))
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .padding(.top, 5).padding(.bottom, 2)
                Text(detail(step))
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(hex: "#6E5A48"))
                    .fixedSize(horizontal: false, vertical: true)
                if let button = buttonTitle(step) {
                    Button { tap(step) } label: {
                        Text(button)
                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16).frame(height: 38)
                            .background(RoundedRectangle(cornerRadius: 14).fill(Color(hex: "#E9763D")).shadow(color: ink, radius: 0, y: 3))
                            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(ink, lineWidth: 2))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 9)
                }
            }
            .foregroundStyle(ink)
            .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20).fill(Color(hex: "#FFF8EC")).shadow(color: Color(hex: "#5A3D29").opacity(0.25), radius: 0, y: 4))
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Color(hex: "#5A3D29"), lineWidth: 2.5))
            .accessibilityElement(children: .combine)
        }
    }

    private var myRoom: Room? { store.rooms.first { $0.id == GameConfig.bedroomID(for: store.uid) } }
    private var myRoomName: String { myRoom.map { Treehouse.label(for: $0) } ?? "room" }

    private func title(_ step: Int) -> String {
        switch step {
        case 0: return "Make your empty room cozy"
        case 1: return "Pick something new at the Store"
        case 2: return "Invite your friends"
        default: return "You're all settled in!"
        }
    }

    private func detail(_ step: Int) -> String {
        switch step {
        case 0:
            let furnished = myRoom.map { !store.items(in: $0.id).isEmpty } ?? false
            let inMine = store.currentRoomID != nil && store.currentRoomID == myRoom?.id
            if furnished { return "Looking good! Drag pieces to move them, then tap Done." }
            if inMine && decorating { return "Tap a piece from your welcome gift to place it in the room." }
            if inMine { return "This room is all yours, and it's empty. Tap Decorate." }
            if store.currentRoomID != nil { return "Go back to the tree and open your \(myRoomName)." }
            return "Tap your \(myRoomName) on the tree to go inside."
        case 1:
            return "Spend some of your coins on a piece you like. It waits for you in Decorate."
        case 2:
            return "Each friend who moves in grows a new room on your tree."
        default:
            return (store.house?.members.count ?? 1) > 1
                ? "Visit your friends' rooms, or keep decorating."
                : "Your friends will move in soon. Keep decorating!"
        }
    }

    private func buttonTitle(_ step: Int) -> String? {
        switch step {
        case 0: return nil
        case 1: return "Open the Store"
        case 2: return "Invite friends"
        default: return "Got it"
        }
    }

    private func tap(_ step: Int) {
        switch step {
        case 1: onOpenStore()
        case 2: onInvite()
        default: store.setCoachStep(4)      // closes the guide for good
        }
    }
}

/// "Invite friends": who lives here, the open spots, and the house code to copy.
/// Opens from the guide and from an empty room on the tree.
struct InviteSheet: View {
    @EnvironmentObject var store: HouseStore
    var onCopied: () -> Void

    private let ink = Color(hex: "#3B3D40")

    var body: some View {
        if let house = store.house {
            VStack(alignment: .leading, spacing: 0) {
                Text("Invite friends")
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                Text("Up to \(house.maxPlayers) people share a treehouse. Each friend who moves in grows a new room on the tree.")
                    .font(.system(size: 13.5, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(hex: "#6E5A48"))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)

                HStack(spacing: 8) {
                    ForEach(0..<max(house.maxPlayers, house.members.count), id: \.self) { i in
                        spot(i < house.members.count ? house.members[i] : nil, house: house)
                    }
                }
                .padding(.top, 12).padding(.bottom, 4)

                HStack(spacing: 6) {
                    ForEach(Array(house.id.enumerated()), id: \.offset) { pair in
                        Text(String(pair.element))
                            .font(.system(size: 22, weight: .black, design: .rounded))
                            .frame(maxWidth: .infinity).frame(height: 48)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color(hex: "#FBEFD0")))
                            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color(hex: "#E3D3B5"), lineWidth: 2))
                    }
                }
                .padding(.top, 10).padding(.bottom, 12)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("House code \(house.id.map(String.init).joined(separator: " "))")

                Button {
                    UIPasteboard.general.string = house.id
                    Haptics.light()
                    Sound.play("ui_copy")
                    store.status = "Code \(house.id) copied. Send it to a friend!"
                    onCopied()
                } label: {
                    Text("Copy house code")
                        .font(.system(size: 16, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity).frame(height: 46)
                        .background(RoundedRectangle(cornerRadius: 16).fill(Color(hex: "#E9763D")).shadow(color: ink, radius: 0, y: 3))
                        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(ink, lineWidth: 2))
                }
                .buttonStyle(.plain)
                ShareLink(item: "Come live in my treehouse in Cosy Home! House code: \(house.id)") {
                    Text("Send an invite message")
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .foregroundStyle(ink)
                        .frame(maxWidth: .infinity).frame(height: 40)
                }
                .padding(.top, 8)
                Spacer(minLength: 0)
            }
            .foregroundStyle(ink)
            .padding(.horizontal, 18).padding(.top, 24)
            .presentationDetents([.height(390)])
            .presentationDragIndicator(.visible)
            .presentationBackground(Color(hex: "#FFFDF7"))
        }
    }

    @ViewBuilder
    private func spot(_ member: String?, house: House) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14)
        if let member {
            VStack(spacing: 1) {
                AvatarFace(look: store.avatar(of: member), size: 30,
                           fallback: Treehouse.look(forMemberIndex: store.lookIndex(of: member)).id)
                Text(member == store.uid ? "you" : house.name(of: member))
                    .font(.system(size: 10, weight: .heavy, design: .rounded)).lineLimit(1)
            }
            .frame(maxWidth: .infinity).frame(height: 56)
            .background(shape.fill(Color(hex: "#FFF1E2")))
            .overlay(shape.strokeBorder(Color(hex: "#5A3D29"), lineWidth: 2))
        } else {
            Text("open")
                .font(.system(size: 12, weight: .heavy, design: .rounded))
                .foregroundStyle(Color(hex: "#8A7A66"))
                .frame(maxWidth: .infinity).frame(height: 56)
                .overlay(shape.strokeBorder(Color(hex: "#C9B79C"), style: StrokeStyle(lineWidth: 2, dash: [5])))
        }
    }
}
