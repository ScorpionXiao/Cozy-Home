import SwiftUI

/// "My treehouses": your character, the treehouses you're in (tap one to switch), and a button to
/// build or join another one. Opens as a sheet from the tree's name sign; `onDone` closes it.
///
/// Building and joining use the start screens (UI/Onboarding), and so does changing your
/// character: this sheet only sets `store.addingHouse` / `store.editingCharacter`, RootView does the rest.
/// Same rows and actions as before, dressed in the treehouse colours (TreeStyle.swift).
struct LobbyView: View {
    @EnvironmentObject var store: HouseStore
    var onDone: (() -> Void)? = nil

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button {
                        Sound.play("ui_card")
                        onDone?()
                        store.editingCharacter = true
                    } label: {
                        HStack(spacing: 14) {
                            AvatarFace(look: store.myLook, size: 48)
                                .background(Circle().fill(TH.panel))
                                .overlay(Circle().strokeBorder(TH.honey, lineWidth: 2))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(store.myName).font(OB.title(18))
                                Text("Change my character or name").font(OB.text(12.5)).foregroundStyle(TH.soft)
                            }
                            Spacer()
                            OBIcon(name: "edit", size: 18)
                        }
                        .padding(.vertical, 6)
                    }
                    .foregroundStyle(TH.brown)
                } header: {
                    THHeader(text: "Me")
                }
                .listRowBackground(TH.card)

                if !store.myHouses.isEmpty {
                    Section {
                        ForEach(store.myHouses, id: \.id) { house in houseRow(house) }
                    } header: {
                        THHeader(text: "My treehouses")
                    }
                    .listRowBackground(TH.card)
                }

                Section {
                    Button {
                        Sound.play("ui_card")
                        onDone?()
                        store.addingHouse = true
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "plus").font(.system(size: 15, weight: .heavy))
                            Text("Build or join another treehouse").font(OB.title(16)).padding(.top, 2)
                        }
                        .foregroundStyle(store.busy || store.uid.isEmpty ? TH.card : TH.butter)
                        .frame(maxWidth: .infinity).frame(height: 48)
                        .background(RoundedRectangle(cornerRadius: 18).fill(store.busy || store.uid.isEmpty ? TH.off : TH.brown))
                    }
                    .buttonStyle(PressStyle())
                    .disabled(store.busy || store.uid.isEmpty)
                } footer: {
                    Text("You can live in several treehouses at once, whether you built them or not. You get your own room in each.")
                        .font(OB.text(12)).foregroundStyle(TH.soft)
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
            }
            .thList()
            // Our own title bar: the system one wraps the Done button in a glass ring.
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                THSheetHeader(title: "My treehouses", onDone: onDone)
            }
        }
        .presentationBackground(TH.panel)
    }

    private func houseRow(_ house: House) -> some View {
        let current = house.id == store.house?.id
        let mine = house.ownerID == store.uid
        return Button {
            if current {
                Sound.play("ui_sheet_down")
            } else {                    // climbing over to another tree
                Haptics.selection()
                Sound.play("sfx_ladder")
            }
            store.switchHouse(to: house.id)
            onDone?()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: mine ? "crown.fill" : "house.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(mine ? TH.butter : TH.brown)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(mine ? TH.honey : TH.panel))
                VStack(alignment: .leading, spacing: 2) {
                    Text(house.name).font(OB.title(16)).padding(.top, 2)
                    Text("\(house.id) · \(mine ? "you own it" : "owner: \(house.ownerName)") · \(house.members.count)/\(house.maxPlayers) players")
                        .font(OB.text(11.5)).foregroundStyle(TH.soft)
                }
                Spacer(minLength: 8)
                if current {
                    Text("Here now")
                        .font(OB.text(11)).foregroundStyle(TH.brown)
                        .padding(.horizontal, 9).padding(.vertical, 3)
                        .background(Capsule().fill(TH.butter))
                        .overlay(Capsule().strokeBorder(TH.honey, lineWidth: 1.5))
                } else {
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(TH.soft)
                }
            }
            .padding(.vertical, 5)
        }
        .foregroundStyle(TH.brown)
    }
}
