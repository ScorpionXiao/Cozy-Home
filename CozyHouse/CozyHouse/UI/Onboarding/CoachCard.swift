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

    var body: some View {
        if let step = store.coachStep {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    // Done steps are sage, the step you're on is the orange-red "needs you", the rest light honey.
                    ForEach(0..<3, id: \.self) { i in
                        Capsule()
                            .fill(i < step ? TH.sage : (i == step ? TH.alert : TH.panel))
                            .frame(width: 22, height: 6)
                    }
                    Text(step < 3 ? "STEP \(step + 1) OF 3" : "DONE")
                        .font(OB.text(10.5)).kerning(1.2)
                        .foregroundStyle(TH.soft)
                }
                Text(title(step))
                    .font(OB.title(18))
                    .padding(.top, 8).padding(.bottom, 4)
                Text(detail(step))
                    .font(OB.text(13.5))
                    .foregroundStyle(TH.soft)
                    .fixedSize(horizontal: false, vertical: true)
                if let button = buttonTitle(step) {
                    Button { tap(step) } label: {
                        THButtonLabel(title: button, size: 16, height: 40)
                    }
                    .buttonStyle(PressStyle())
                    .padding(.top, 14)
                }
            }
            .foregroundStyle(TH.brown)
            .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .thCard(radius: 24)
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
        case 1:
            Sound.play("shop_open")
            onOpenStore()
        case 2:
            Sound.play("ui_sheet_up")
            onInvite()
        default:
            Haptics.light()
            Sound.play("ui_save")
            store.setCoachStep(4)           // closes the guide for good
        }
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
                ShareLink(item: "Come live in my treehouse in Cosy Home! House code: \(house.id)") {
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
                AvatarFace(look: store.avatar(of: member), size: 30,
                           fallback: Treehouse.look(forMemberIndex: store.lookIndex(of: member)).id)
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
