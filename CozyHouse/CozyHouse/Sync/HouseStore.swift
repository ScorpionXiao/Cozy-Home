import Foundation
import FirebaseAuth
import FirebaseFirestore

/// All online logic: sign-in, create/join a house, live listeners, edits, presence.
/// The UI and the SpriteKit scene only read the @Published values and call the methods below.
///
/// - Sign-in: anonymous Firebase Auth, one player id per install (phone + Simulator = 2 players).
/// - Every house has the shared treehouse rooms (big deck, café, reading nook), and every player
///   who joins gets a bedroom automatically ("bedroom_<their id>"): the peach pod, the cottage or the
///   basket nook on the tree. New rooms start with the design's starting furniture.
/// - Live updates: snapshot listeners. Conflicts: last write wins.
/// - Permissions are enforced on the server by firestore.rules; the checks here are just for the UI.
@MainActor
final class HouseStore: ObservableObject {
    @Published var status = "Starting…"
    @Published var uid = ""
    @Published var myName: String
    @Published var busy = false

    @Published var house: House?
    /// Every house you're a member of (you can be in several and switch between them).
    @Published private(set) var myHouses: [House] = []
    @Published private(set) var allRooms: [Room] = []
    @Published private(set) var itemsByRoom: [String: [PlacedItem]] = [:]
    @Published private(set) var presence: [String: PlayerPresence] = [:]
    /// My coins and storage in the open house. Everyone starts with 500 coins (startCoins in the catalog; Shannon, 14 Nov).
    @Published private(set) var wallet = Wallet(coins: Treehouse.catalog.startCoins)
    /// False until the wallet has arrived from Firebase (no buying before that).
    @Published private(set) var walletLoaded = false

    // Tasks, XP and badges (HouseStore+Progression.swift; Rumik's doc, 18 Nov).
    /// My XP, counts, badges and this week's numbers in the open treehouse (players/{uid}, beside the coins).
    @Published var progress = PlayerProgress()
    /// Every member's progress, mine included (for this week's stars and friends' badges).
    @Published var everyone: [String: PlayerProgress] = [:]
    /// My three tasks today (kept on the phone, like the chores).
    @Published var dayTasks: DayTasks?
    /// The treehouse's task today (cozyHouses/{code}/daily/{day}).
    @Published var community: CommunityDay?
    /// A level just reached: the level-up card shows it until it's closed.
    @Published var levelUp: Int?
    /// The Shop marks pieces from levels above this as "New" (raised when the Shop closes).
    @Published var shopSeenLevel = 1
    /// The day whose treehouse-task share I've collected (kept on the phone).
    @Published var communityCollectedDay = ""
    var communityListener: ListenerRegistration?
    var communityDayKey = ""
    /// nil = looking at the house overview; otherwise the room you're inside.
    @Published var currentRoomID: String?

    /// Signed in and looked up which treehouses I'm in (the splash screen waits for this).
    @Published private(set) var ready = false
    /// A treehouse is being opened; `house` arrives a moment later.
    @Published private(set) var loadingHouse = false
    /// The character I made (nil until the character creator is finished once).
    @Published private(set) var myLook: AvatarLook? = AvatarLook.loadSaved()
    /// Set from "My treehouses": the start screens open again to build or join another treehouse.
    @Published var addingHouse = false
    /// Set from House settings (or "My treehouses"): the character creator opens again.
    @Published var editingCharacter = false
    /// The café is open (kept here, not in HouseView, so it stays open if the game screen is rebuilt).
    @Published var inCafe = false
    /// A café gift you're taking to a friend's room (Shannon, 19 Nov): kept here, not in HouseView, so it survives the
    /// game screen being rebuilt (the app coming back to the front reloads the treehouse).
    @Published var carrying: CarriedGift?
    /// The first-steps guide in the open treehouse: 0 furnish your room, 1 visit the Store,
    /// 2 invite a friend, 3 all done (card still showing); nil = no guide (finished, or an older treehouse).
    @Published private(set) var coachStep: Int?
    /// Goes up with every purchase (the guide's Store step watches it).
    @Published private(set) var purchases = 0

    lazy var db = Firestore.firestore()
    private var houseListeners: [ListenerRegistration] = []
    private var itemListeners: [String: ListenerRegistration] = [:]
    private var myHousesListener: ListenerRegistration?
    private var heartbeat: Task<Void, Never>?
    private var started = false
    private var checkedBedroom = false
    private var checkedSharedRooms = false
    private var reclaimedPlazaIDs = Set<String>()       // old-plaza pieces already sent back to your storage
    private var decoratingNow = false
    private var roomsFromServer = false
    /// Rooms whose furniture has arrived from the server at least once (not just the phone's cache).
    private var itemsFromServer = Set<String>()

    init() {
        myName = UserDefaults.standard.string(forKey: "nickname") ?? "Player\(Int.random(in: 100...999))"
    }

    // MARK: - Derived values for the UI

    var isOwner: Bool { house?.ownerID == uid && !uid.isEmpty }

    /// An older treehouse whose owner has added the terraces (GameConfig.terracesRoomID): the old plaza is hidden.
    private var plazaReplaced: Bool { allRooms.contains { $0.id == GameConfig.terracesRoomID } }

    /// The big deck's room: the terraces' own room in an older treehouse that got them, otherwise "living".
    var bigDeckRoomID: String { plazaReplaced ? GameConfig.terracesRoomID : GameConfig.livingRoomID }

    /// Rooms to show, in tab order: shared rooms first, then one bedroom per current member (join order).
    var rooms: [Room] {
        guard let house else { return [] }
        let shared = allRooms
            .filter { $0.kind == .shared && !(plazaReplaced && $0.id == GameConfig.livingRoomID) }
            .sorted { $0.order < $1.order }
        let bedrooms = house.members.compactMap { member in
            allRooms.first { $0.kind == .bedroom && $0.ownerID == member }
        }
        return shared + bedrooms
    }

    var currentRoom: Room? { rooms.first { $0.id == currentRoomID } }

    func items(in roomID: String) -> [PlacedItem] {
        var list = (itemsByRoom[roomID] ?? []).filter { !ItemCatalog.retired.contains($0.type) }
        if let tryOn, tryOn.roomID == roomID { list.append(tryOn.item) }
        return list
    }

    /// Bedroom: owner + players they allowed. Shared room: everyone except blocked players; the house owner always.
    func canEdit(_ room: Room) -> Bool {
        room.canEdit(by: uid) || (room.kind == .shared && isOwner)
    }

    /// Can I change who may decorate this room? Bedrooms: their owner. Shared rooms: the house owner.
    func canManagePermissions(of room: Room) -> Bool {
        room.kind == .bedroom ? room.ownerID == uid : isOwner
    }

    /// Does this player have decorating rights in the room (for the toggles in settings)?
    func canEdit(_ room: Room, player: String) -> Bool {
        room.canEdit(by: player) || (room.kind == .shared && player == house?.ownerID)
    }

    /// Message when you try to decorate a room you can't.
    func noPermissionMessage(for room: Room) -> String {
        guard let house else { return "You can't decorate here" }
        switch room.kind {
        case .bedroom: return "Oops, you can't decorate here. Only \(house.name(of: room.ownerID)) can, unless they let you."
        case .shared: return "Oops, you can't decorate here. \(house.ownerName) switched it off for you."
        }
    }

    /// "The café", "Your peach pod", "Lisa's cottage"...
    func displayName(of room: Room) -> String {
        switch room.kind {
        case .shared: return room.name
        case .bedroom:
            let label = Treehouse.label(for: room)
            return room.ownerID == uid ? "Your \(label)" : "\(house?.name(of: room.ownerID) ?? "Player")'s \(label)"
        }
    }

    /// Which character picture a player uses: by their place in the house's member list.
    func lookIndex(of player: String) -> Int {
        house?.members.firstIndex(of: player) ?? 0
    }

    /// The character a player made, if they made one (theirs arrives with their presence).
    func avatar(of player: String) -> AvatarLook? {
        player == uid ? myLook : presence[player]?.look
    }

    /// How a player is drawn everywhere: the ready-made character they picked, or (until their choice arrives,
    /// or if they made a character before the five existed) one of the five by their place in the house.
    func displayLook(of player: String) -> AvatarLook {
        if let look = avatar(of: player), look.preset != nil { return look }
        return .preset(Characters.forMember(index: lookIndex(of: player)).id)
    }

    /// Line under the room name: where the bedroom's owner is ("Jo is away · 1d"), or who's here.
    func statusLine(for room: Room) -> String? {
        guard let house else { return nil }
        let here = visitors(in: room.id).map(\.name)
        if room.kind == .shared || room.ownerID == uid {
            return here.isEmpty ? (room.ownerID == uid ? "Your room" : nil) : here.joined(separator: ", ") + " here"
        }
        let name = house.name(of: room.ownerID)
        guard let p = presence[room.ownerID], p.updatedAt != .distantPast else { return "\(name) hasn't been home yet" }
        if p.isOnline {
            if p.roomID == room.id { return "\(name) is here" }
            if let other = rooms.first(where: { $0.id == p.roomID }) { return "\(name) is in \(displayName(of: other))" }
            return "\(name) is home"
        }
        return "\(name) is away · \(Self.timeAgo(p.updatedAt))"
    }

    static func timeAgo(_ date: Date) -> String {
        let s = Date().timeIntervalSince(date)
        if s < 3600 { return "\(max(1, Int(s / 60)))m" }
        if s < 86400 { return "\(Int(s / 3600))h" }
        return "\(Int(s / 86400))d"
    }

    /// Other players who are online and in this room right now (shown as wandering NPCs).
    func visitors(in roomID: String) -> [PlayerPresence] {
        presence.values
            .filter { $0.id != uid && $0.roomID == roomID && $0.isOnline && (house?.members.contains($0.id) ?? false) }
            .sorted { $0.id < $1.id }
    }

    // MARK: - Startup

    func start() async {
        guard !started else { return }
        started = true
        do {
            if let user = Auth.auth().currentUser {
                uid = user.uid
            } else {
                uid = try await Auth.auth().signInAnonymously().user.uid
            }
            let snap = try await housesRef
                .whereField("members", arrayContains: uid)
                .getDocuments()
            let codes = snap.documents.map(\.documentID)
            listenToMyHouses()
            // Reopen the house you were in last time, or any house you're in.
            if let last = UserDefaults.standard.string(forKey: Self.lastHouseKey), codes.contains(last) {
                open(last)
            } else if let first = codes.first {
                open(first)
            } else {
                status = "Create a house, or join one with a code"
            }
            ready = true
        } catch {
            started = false
            handle(error)
        }
    }

    // MARK: - Create / join / leave

    /// Returns true when the treehouse was planted (it's then the open one).
    @discardableResult
    func createHouse(name: String = "Maple Tree") async -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        busy = true; defer { busy = false }
        do {
            // 4 digits = 10,000 codes, so make sure this one isn't taken.
            var code = Self.makeCode()
            var tries = 0
            while try await housesRef.document(code).getDocument().exists {
                tries += 1
                guard tries < 20 else { status = "Couldn't find a free house code. Try again"; return false }
                code = Self.makeCode()
            }
            try await housesRef.document(code).setData([
                "name": trimmed.isEmpty ? "Maple Tree" : String(trimmed.prefix(30)),
                "ownerID": uid,
                "members": [uid],
                "memberNames": [uid: myName],
                "maxPlayers": GameConfig.defaultMaxPlayers,
                "createdAt": FieldValue.serverTimestamp(),
            ])
            // Rooms are written after the house exists, so the rules can see we're a member.
            for (index, shared) in GameConfig.sharedRooms.enumerated() {
                try await createSharedRoom(shared, order: index, in: code)
            }
            try await createMyBedroom(in: code)
            startCoach(in: code)
            listenToMyHouses()
            open(code)
            status = "House created. Send the code to your teammate"
            return true
        } catch {
            handle(error)
            return false
        }
    }

    /// What the join screen shows for a code before you move in.
    enum HouseLookup: Equatable {
        case found(House)
        case full(House)
        case notFound
        case failed(String)
    }

    /// Looks a treehouse up by its code without joining it.
    func lookUp(code: String) async -> HouseLookup {
        guard !uid.isEmpty else { return .failed("Still signing in. Try again in a moment") }
        do {
            let doc = try await housesRef.document(code).getDocument()
            guard let data = doc.data() else { return .notFound }
            let house = Self.parseHouse(id: code, data)
            return house.isFull && !house.members.contains(uid) ? .full(house) : .found(house)
        } catch {
            handle(error)
            return .failed(status)
        }
    }

    /// Returns true when you're in (the treehouse is then the open one).
    @discardableResult
    func join(code raw: String) async -> Bool {
        // Keep only letters/digits, so a pasted "Join my house with code K7PQ2M" also works
        // Take the last word, so a pasted "Join my house with code 4821" also works.
        // New codes are 4 digits; houses made earlier have 6 letters/digits and still work.
        let code = raw.uppercased().split(whereSeparator: { !($0.isLetter || $0.isNumber) }).last.map(String.init) ?? ""
        guard (code.count == 4 && code.allSatisfy(\.isNumber)) || code.count == 6 else {
            status = "Type the 4-digit house code first"
            return false
        }
        busy = true; defer { busy = false }
        do {
            let ref = housesRef.document(code)
            let doc = try await ref.getDocument()
            guard let data = doc.data() else { status = "No house with code \(code)"; return false }
            let members = data["members"] as? [String] ?? []
            let maxPlayers = data["maxPlayers"] as? Int ?? GameConfig.defaultMaxPlayers
            if !members.contains(uid) {
                guard members.count < maxPlayers else {
                    status = "That house is full (\(maxPlayers) players). The owner can allow more in House settings."
                    return false
                }
                try await ref.updateData([
                    "members": FieldValue.arrayUnion([uid]),
                    "memberNames.\(uid)": myName,
                ])
                startCoach(in: code)
            }
            try await createMyBedroom(in: code)
            listenToMyHouses()
            open(code)
            status = "Joined \(data["name"] as? String ?? "house") \(code)"
            return true
        } catch {
            handle(error)
            return false
        }
    }

    func leaveHouse() async {
        guard let house, !isOwner else { return }
        do {
            try await presenceRef(house.id).document(uid).delete()
            try await housesRef.document(house.id).updateData(["members": FieldValue.arrayRemove([uid])])
        } catch {
            handle(error)
        }
        // Your bedroom stays in the database, so if you rejoin your furniture is still there.
        close()
        openAnotherHouse(except: house.id)
        status = "You left \(house.name)"
    }

    /// Switch to another house you're a member of.
    func switchHouse(to code: String) {
        guard code != house?.id else { return }
        open(code)
        status = "Welcome to \(myHouses.first { $0.id == code }?.name ?? "the house")"
    }

    /// Owner only: deletes the house with all its rooms, furniture and presence, for everyone.
    /// Firestore doesn't delete sub-collections by itself, so we delete every document, then the house.
    func deleteHouse() async {
        guard let house, isOwner else { return }
        busy = true; defer { busy = false }
        let code = house.id
        close()
        do {
            var refs: [DocumentReference] = []
            for room in try await roomsRef(code).getDocuments().documents {
                refs += try await itemsRef(code, room.documentID).getDocuments().documents.map(\.reference)
                refs.append(room.reference)
            }
            refs += try await presenceRef(code).getDocuments().documents.map(\.reference)
            refs += try await playersRef(code).getDocuments().documents.map(\.reference)
            refs += try await dailyRef(code).getDocuments().documents.map(\.reference)
            // the scrapbook's drawings and saved copies (Scrapbook/ScrapbookStore.swift)
            refs += try await housesRef.document(code).collection("drawings").getDocuments().documents.map(\.reference)
            refs += try await housesRef.document(code).collection("keepsakes").getDocuments().documents.map(\.reference)
            // Batches hold at most 500 writes.
            for start in stride(from: 0, to: refs.count, by: 450) {
                let batch = db.batch()
                refs[start..<min(start + 450, refs.count)].forEach { batch.deleteDocument($0) }
                try await batch.commit()
            }
            // The house goes last: the rules need it to check that we're the owner.
            try await housesRef.document(code).delete()
            openAnotherHouse(except: code)
            status = "House \(code) was deleted"
        } catch {
            handle(error)
            open(code)          // something failed: go back into the (partly deleted) house
        }
    }

    // MARK: - Settings

    func setNickname(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        myName = String(trimmed.prefix(12))
        UserDefaults.standard.set(myName, forKey: "nickname")
        guard let house else { return }
        housesRef.document(house.id).updateData(["memberNames.\(uid)": myName], completion: report)
        writePresence()
    }

    /// Save the character from the character creator: on this phone, and for the other players
    /// (it travels with your presence, in every treehouse you open).
    func setLook(_ look: AvatarLook) {
        myLook = look.clamped
        look.clamped.save()
        writePresence()
    }

    /// Owner only.
    func renameHouse(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let house, isOwner, !trimmed.isEmpty else { return }
        housesRef.document(house.id).updateData(["name": String(trimmed.prefix(30))], completion: report)
    }

    /// The tree's background, shared by the whole house: any member may change it (House settings).
    func setTreeBackground(_ id: String) {
        guard let house, house.members.contains(uid), Treehouse.treeBackgrounds.contains(where: { $0.id == id }),
              id != house.treeBg else { return }
        self.house?.treeBg = id                 // show it straight away; the listener confirms it
        housesRef.document(house.id).updateData(["treeBg": id], completion: report)
    }

    /// Give a player decorating rights in a room, or take them away.
    /// Bedrooms: the bedroom's owner decides (stored as `editors`).
    /// Shared rooms: the house owner decides (stored as `blocked`, since everyone can edit by default).
    func setPermission(_ allowed: Bool, for player: String, in room: Room) {
        guard let house, canManagePermissions(of: room), player != room.ownerID, player != house.ownerID || room.kind == .bedroom else { return }
        let change = allowed ? FieldValue.arrayUnion([player]) : FieldValue.arrayRemove([player])
        let undo = allowed ? FieldValue.arrayRemove([player]) : FieldValue.arrayUnion([player])
        let field = room.kind == .bedroom ? "editors" : "blocked"
        roomsRef(house.id).document(room.id).updateData([field: room.kind == .bedroom ? change : undo], completion: report)
    }

    /// Owner only. Raising this lets more players join; each new player gets a bedroom.
    func setMaxPlayers(_ n: Int) {
        guard let house, isOwner else { return }
        let value = max(min(n, GameConfig.maxPlayersLimit), house.members.count, 1)
        housesRef.document(house.id).updateData(["maxPlayers": value], completion: report)
    }

    // MARK: - Rooms

    /// Enter a room, or pass nil to go back to the house overview.
    func enterRoom(_ id: String?) {
        if tryOn?.roomID != id { tryOn = nil }
        currentRoomID = id
        if let room = currentRoom { tidyFloor(of: room) }
        if id == nil { decoratingNow = false }
        ensureGiftNook()
        writePresence()
        noteRoomEntered()
    }

    /// Call when Decorate opens or closes. The others see you stand still and think while you decorate.
    func setDecorating(_ on: Bool) {
        guard on != decoratingNow else { return }
        decoratingNow = on
        writePresence()
    }

    /// Is this player decorating right now (in the room they're in)?
    func isDecorating(_ player: String) -> Bool {
        player == uid ? decoratingNow : (presence[player]?.activity == "decorating")
    }

    // MARK: - Items (grid placement)

    /// Places a new piece at the free spot nearest the middle of the floor (or wall). Returns its id.
    @discardableResult
    func addItem(_ def: ItemDefinition, to room: Room) -> String? {
        guard let house, canEdit(room) else { return nil }
        guard wallet.count(def.id) > 0 else {
            status = "You don't have a \(def.name.lowercased()) in storage. Buy one in the Shop"
            return nil
        }
        guard let found = GridLogic.freeSpot(for: def, room: room, items: items(in: room.id)) else {
            status = "No free squares left in this room"
            return nil
        }
        var next = wallet
        next.bag[def.id] = wallet.count(def.id) - 1
        saveWallet(next)
        let (spot, surface) = found
        let ref = itemsRef(house.id, room.id).document()
        // Firestore shows local writes in the listeners immediately, then syncs in the background.
        ref.setData([
            "type": def.id,
            "surface": surface.rawValue,
            "col": spot.col,
            "row": spot.row,
            "rotation": 0,
            "placedBy": uid,
            "lastEditor": myName,
            "updatedAt": FieldValue.serverTimestamp(),
        ], completion: report)
        return ref.documentID
    }

    /// Move an item to another cell, possibly on another surface (a painting to a side wall).
    func moveItem(_ item: PlacedItem, to origin: GridPoint, on surface: Surface) {
        guard let house, let room = rooms.first(where: { $0.id == item.roomID }), canEdit(room) else { return }
        guard GridLogic.canPlace(item.definition, at: origin, on: surface, room: room,
                                 items: items(in: room.id), ignoring: item.id) else { return }
        itemsRef(house.id, room.id).document(item.id).updateData([
            "surface": surface.rawValue,
            "col": origin.col,
            "row": origin.row,
            "lastEditor": myName,
            "updatedAt": FieldValue.serverTimestamp(),
        ], completion: report)
    }

    /// Mirror a piece left to right (the pictures only have a front view, so pieces can't turn).
    func flipItem(_ item: PlacedItem) {
        guard let house, let room = rooms.first(where: { $0.id == item.roomID }), canEdit(room) else { return }
        itemsRef(house.id, room.id).document(item.id).updateData([
            "rotation": item.isFlipped ? 0 : 1,
            "lastEditor": myName,
            "updatedAt": FieldValue.serverTimestamp(),
        ], completion: report)
    }

    /// Takes a piece out of the room and into YOUR storage (furniture is never deleted).
    func putAway(_ item: PlacedItem) {
        guard let house, let room = rooms.first(where: { $0.id == item.roomID }), canEdit(room) else { return }
        guard !ItemCatalog.staysInRoom(item.type) else {
            status = "The gift nook stays in your room"
            return
        }
        itemsRef(house.id, room.id).document(item.id).delete(completion: report)
        guard ItemCatalog.item(item.type) != nil else { return }      // unknown piece from another version
        var next = wallet
        next.bag[item.type] = wallet.count(item.type) + 1
        saveWallet(next)
        status = "The \(item.definition.name.lowercased()) is in your storage"
    }

    // MARK: - Store, coins and storage

    /// How many of a piece you have: in storage plus the ones you placed in rooms.
    func ownCount(_ def: ItemDefinition) -> Int {
        wallet.count(def.id) + itemsByRoom.values.joined().filter { $0.type == def.id && $0.placedBy == uid }.count
    }

    func owns(_ kind: Treehouse.Kind) -> Bool { kind.price == 0 || wallet.count(kind.bagKey) > 0 }

    /// Buy a piece: it goes to your storage, ready to place in Decorate.
    @discardableResult
    func buy(_ def: ItemDefinition) -> Bool {
        guard house != nil, walletLoaded, wallet.coins >= def.price else { return false }
        guard isUnlocked(def) else { status = lockedMessage(def); return false }
        var next = wallet
        next.coins -= def.price
        next.bag[def.id] = wallet.count(def.id) + 1
        saveWallet(next)
        purchases += 1
        noteBought()
        status = "Bought the \(def.name.lowercased()). It's waiting in Decorate"
        return true
    }

    /// Buy a kind of space: once only. (Trying it on the tree and tapping ✓ also switches your room to it; Decorate →
    /// Space switches between the ones you own.)
    @discardableResult
    func buy(_ kind: Treehouse.Kind) -> Bool {
        guard house != nil, walletLoaded, !owns(kind) else { return false }
        guard wallet.coins >= kind.price else {
            status = "You need \(kind.price - wallet.coins) more coins for the \(kind.name)"
            return false
        }
        var next = wallet
        next.coins -= kind.price
        next.bag[kind.bagKey] = 1
        saveWallet(next)
        purchases += 1
        status = "The \(kind.name) is yours!"
        return true
    }

    // MARK: - Activities: chores that are mini-games (Mia's chores from the HTML game, 14 Nov)

    /// When each chore was last done, by chore id (this player, this treehouse; kept on the phone).
    @Published private(set) var choreDone: [String: Date] = [:]

    private func choresKey(_ code: String) -> String { "chores_\(code)_\(uid)" }

    private func loadChores(_ code: String) {
        let saved = UserDefaults.standard.dictionary(forKey: choresKey(code)) as? [String: Double] ?? [:]
        choreDone = saved.mapValues { Date(timeIntervalSince1970: $0) }
    }

    /// Every chore in this treehouse: the shared rooms' (big deck, café, reading nook), your own room's, and
    /// watering each friend's plant in their room.
    var chores: [Chore] {
        guard let house else { return [] }
        let roomIDs = Set(rooms.map(\.id))
        var list: [Chore] = []
        for game in Minigames.all {
            let roomID: String
            switch game.room {
            case "deck": roomID = bigDeckRoomID
            case "cafe": roomID = "cafe"
            case "nook": roomID = "nook"
            default: roomID = GameConfig.bedroomID(for: uid)          // "pod": your own room
            }
            guard roomIDs.contains(roomID) else { continue }
            list.append(Chore(id: game.id, game: game, roomID: roomID, name: game.name, todo: game.todo,
                              doneStatus: game.doneStatus))
        }
        if let plant = Minigames.game("plant") {
            for member in house.members where member != uid {
                let roomID = GameConfig.bedroomID(for: member)
                guard roomIDs.contains(roomID) else { continue }
                let name = house.name(of: member)
                list.append(Chore(id: "plant_\(member)", game: plant, roomID: roomID, name: "Water \(name)'s plant",
                                  todo: "\(name)'s plant looks thirsty", hint: plant.hint,
                                  doneTitle: "\(name) will see you watered it!", doneStatus: "\(name)'s plant is watered"))
            }
        }
        return list
    }

    func isReady(_ chore: Chore, at now: Date = Date()) -> Bool {
        if GameConfig.allChoresReady { return true }
        return ChoreClock.isReady(doneAt: choreDone[chore.id], now: now)
    }

    /// When a done chore turns up again (a few hours later, or the next morning if that's sooner).
    func readyAgain(_ chore: Chore) -> Date? {
        choreDone[chore.id].map { ChoreClock.readyAgain(doneAt: $0) }
    }

    func readyChores(in roomID: String? = nil, at now: Date = Date()) -> [Chore] {
        chores.filter { (roomID == nil || $0.roomID == roomID) && isReady($0, at: now) }
    }

    /// Retired pieces waiting in your storage go back for their price.
    private func refundRetired() {
        let stored = wallet.bag.filter { ItemCatalog.retired.contains($0.key) && $0.value > 0 }
        guard !stored.isEmpty, walletLoaded else { return }
        var next = wallet
        for (id, count) in stored {
            next.bag[id] = 0
            next.coins += (Treehouse.catalog.pieces[id]?.price ?? 0) * count
        }
        saveWallet(next)
    }

    /// Finished a mini-game: the chore is done for a while, and its coins are yours.
    func completeChore(_ chore: Chore) {
        guard let house else { return }
        choreDone[chore.id] = Date()
        UserDefaults.standard.set(choreDone.mapValues(\.timeIntervalSince1970), forKey: choresKey(house.id))
        // Coins and XP in one save, then the tasks, the treehouse's task and badges (HouseStore+Progression.swift).
        finishChore(chore)            // also sets the message: "The deck is sparkling · +55 coins · +11 XP"
    }

    // MARK: - Trying a piece before buying it (Shannon, 14 Nov)
    //
    // Tapping furniture in the Store puts it straight into the room you're in, on this phone only. Drag it around;
    // the green check buys it and leaves it there, the red X takes it away again. Nothing is paid or saved before that.

    struct TryOn: Equatable {
        let type: String
        let roomID: String
        var col: Int
        var row: Int
        var surface: Surface
        var flipped = false

        var item: PlacedItem {
            PlacedItem(id: HouseStore.tryOnID, roomID: roomID, type: type, surface: surface, col: col, row: row,
                       rotation: flipped ? 1 : 0, placedBy: "", lastEditor: "")
        }
        var definition: ItemDefinition { ItemCatalog.item(type) ?? ItemCatalog.unknown }
    }

    static let tryOnID = "try-on"
    @Published private(set) var tryOn: TryOn?

    /// Put a piece from the Store into a room to try it. False if there's no room for it. `spot`: the terraces' spot
    /// you tapped to open the Shop, where it goes if it fits there.
    @discardableResult
    func startTryOn(_ def: ItemDefinition, in room: Room, spot: Int? = nil) -> Bool {
        guard house != nil, canEdit(room) else { return false }
        tryOn = nil
        let here = items(in: room.id)
        // A bed on a bare deck goes in the corner the starter room leaves for it (the guide's first purchase).
        let bedSpot = Treehouse.starterBedSpot
        if Treehouse.isBed(def.id), Treehouse.isBareDeck(room),
           GridLogic.canPlace(def, at: bedSpot, on: .floor, room: room, items: here) {
            tryOn = TryOn(type: def.id, roomID: room.id, col: bedSpot.col, row: bedSpot.row, surface: .floor)
            return true
        }
        guard let found = GridLogic.freeSpot(for: def, room: room, items: here, preferring: spot) else {
            status = GridLogic.spots(in: room).isEmpty
                ? "No free squares left in this room for the \(def.name.lowercased())"
                : "No free spot left that fits the \(def.name.lowercased())"
            return false
        }
        tryOn = TryOn(type: def.id, roomID: room.id, col: found.0.col, row: found.0.row, surface: found.1)
        return true
    }

    func moveTryOn(to origin: GridPoint, on surface: Surface) {
        guard var t = tryOn, let room = rooms.first(where: { $0.id == t.roomID }) else { return }
        guard GridLogic.canPlace(t.definition, at: origin, on: surface, room: room,
                                 items: items(in: room.id), ignoring: Self.tryOnID) else { return }
        t.col = origin.col
        t.row = origin.row
        t.surface = surface
        tryOn = t
    }

    func cancelTryOn() { tryOn = nil }

    /// Mirror the piece being tried on (it's bought the way it faces).
    func flipTryOn() { tryOn?.flipped.toggle() }

    /// Buy the piece being tried on, and leave it right where it stands.
    @discardableResult
    func buyTryOn() -> Bool {
        guard let t = tryOn, let house, let room = rooms.first(where: { $0.id == t.roomID }), canEdit(room) else { return false }
        let def = t.definition
        guard isUnlocked(def) else { status = lockedMessage(def); return false }
        guard walletLoaded, wallet.coins >= def.price else {
            status = "You need \(def.price - wallet.coins) more coins for the \(def.name.lowercased())"
            return false
        }
        var next = wallet
        next.coins -= def.price
        saveWallet(next)
        itemsRef(house.id, room.id).document().setData([
            "type": def.id,
            "surface": t.surface.rawValue,
            "col": t.col,
            "row": t.row,
            "rotation": t.flipped ? 1 : 0,
            "placedBy": uid,
            "lastEditor": myName,
            "updatedAt": FieldValue.serverTimestamp(),
        ], completion: report)
        tryOn = nil
        purchases += 1
        noteBought()
        status = "Bought the \(def.name.lowercased())!"
        return true
    }

    /// Furniture standing where a room no longer has floor (behind a bare deck's railing), that's cut off at the
    /// side of the screen, or (terraces) that isn't in a spot moves to the nearest free spot. Only someone who can edit the room does it, when they come in.
    func tidyFloor(of room: Room) {
        guard let house else { return }
        // Retired pieces you placed here (the loveseat): taken out, and their price back to you.
        let retiredMine = (itemsByRoom[room.id] ?? []).filter { ItemCatalog.retired.contains($0.type) && $0.placedBy == uid }
        if !retiredMine.isEmpty, walletLoaded {
            var next = wallet
            for item in retiredMine {
                itemsRef(house.id, room.id).document(item.id).delete(completion: report)
                next.coins += Treehouse.catalog.pieces[item.type]?.price ?? 0
            }
            saveWallet(next)
        }
        guard canEdit(room) else { return }
        let floor = Treehouse.floorGrid(for: room)
        var items = (itemsByRoom[room.id] ?? []).filter { !ItemCatalog.retired.contains($0.type) }
        for item in items {
            let behindRailing = item.surface == .floor && item.row + item.footprint.rows > floor.rows
            let cutOff = !GridLogic.onScreen(item.definition, at: GridPoint(col: item.col, row: item.row),
                                             on: item.surface, room: room)
            // Terraces: a set placed before the spots (16 Nov) moves into the nearest free spot it fits.
            let offSpot = item.surface == .floor && !GridLogic.spots(in: room).isEmpty
                && !GridLogic.canPlace(item.definition, at: GridPoint(col: item.col, row: item.row), on: .floor,
                                       room: room, items: items, ignoring: item.id)
            guard behindRailing || cutOff || offSpot, ItemCatalog.item(item.type) != nil else { continue }
            let others = items.filter { $0.id != item.id }
            guard let spot = GridLogic.nearestSpot(for: item, room: room, items: others) else { continue }
            itemsRef(house.id, room.id).document(item.id).updateData([
                "col": spot.col, "row": spot.row, "lastEditor": myName, "updatedAt": FieldValue.serverTimestamp(),
            ], completion: report)
            if let i = items.firstIndex(where: { $0.id == item.id }) { items[i].col = spot.col; items[i].row = spot.row }
        }
    }

    /// Switch your own room to a kind you own (nil = back to the room as painted on the tree).
    func setSpace(_ kind: Treehouse.Kind?, for room: Room) {
        guard let house, room.kind == .bedroom, room.ownerID == uid else { return }
        if let kind, !owns(kind) { return }
        roomsRef(house.id).document(room.id).updateData(["space": kind?.id ?? ""], completion: report)
        if kind == nil {                    // back to the bare deck: its floor is shallower
            var bare = room
            bare.space = ""
            tidyFloor(of: bare)
        }
    }

    /// Only I write my wallet (and it's shown right away). Only its own fields are written (saveMine's mergeFields):
    /// the same document also holds my gifts, what I opened, my café basket (see Model/Gifts.swift) and my XP, which
    /// must survive.
    func saveWallet(_ next: Wallet) {
        wallet = next
        saveMine()
    }

    /// My players/{uid} document: coins and storage, and (once it has arrived) my XP, counts, badges and week. Each
    /// field is written whole, and fields left out stay as they are.
    func saveMine() {
        guard let house, !uid.isEmpty else { return }
        var fields: [String: Any] = [
            "coins": wallet.coins,
            "bag": wallet.bag.filter { $0.value > 0 },
            "updatedAt": FieldValue.serverTimestamp(),
        ]
        if walletLoaded { fields.merge(progress.fields) { _, new in new } }
        playersRef(house.id).document(uid).setData(fields, mergeFields: Array(fields.keys), completion: report)
    }

    // MARK: - Live listeners

    private func open(_ code: String) {
        close()
        checkedBedroom = false
        checkedSharedRooms = false
        roomsFromServer = false
        UserDefaults.standard.set(code, forKey: Self.lastHouseKey)
        loadingHouse = true
        coachStep = UserDefaults.standard.object(forKey: coachKey(code)) as? Int
        loadChores(code)
        loadDayState(code)
        let houseDoc = housesRef.document(code)

        houseListeners.append(houseDoc.addSnapshotListener { [weak self] snap, error in
            let data = snap?.data()
            let fromServer = snap?.metadata.isFromCache == false
            Task { @MainActor in
                guard let self else { return }
                if let error { self.handle(error); return }
                // Only the server can say the house is gone: a cached "not found" isn't (it closed the game screen,
                // and the café with it, 17 Nov).
                if data == nil, !fromServer { return }
                guard let data else {
                    self.close()
                    self.openAnotherHouse(except: code)
                    self.status = "House \(code) was deleted by its owner"
                    return
                }
                let house = Self.parseHouse(id: code, data)
                guard house.members.contains(self.uid) else {
                    self.close()
                    self.openAnotherHouse(except: code)
                    self.status = "You are no longer a member of house \(code)"
                    return
                }
                let firstLoad = self.house?.id != code
                // A friend just moved in: their room grows on the tree.
                if let old = self.house, old.id == house.id, house.members.count > old.members.count {
                    Haptics.success()
                    Sound.play("jg_movein")
                }
                self.house = house
                self.loadingHouse = false
                self.houseChanged()
                // The heartbeat's first write happens before the house has loaded (and is skipped), so
                // write now: without it, friends saw a stand-in character for up to a minute.
                if firstLoad { self.writePresence() }
                if firstLoad { self.collectGiftNews(houseCode: code) }       // news that arrived before the house did
                self.ensureSharedRooms(in: code)
                if self.status.hasPrefix("Starting") || self.status.hasPrefix("Create a house") {
                    self.status = self.isOwner ? "You are the owner" : "You are a member"
                }
            }
        })

        houseListeners.append(roomsRef(code).addSnapshotListener(includeMetadataChanges: true) { [weak self] snap, error in
            let rooms = snap?.documents.compactMap { Self.parseRoom(id: $0.documentID, $0.data()) } ?? []
            let fromServer = snap?.metadata.isFromCache == false
            Task { @MainActor in
                guard let self else { return }
                if let error { self.handle(error); return }
                self.allRooms = rooms
                self.listenToItems(of: rooms, house: code)
                self.refreshDay()                       // today's tasks need the rooms (café, nook)
                if fromServer { self.roomsFromServer = true }
                self.ensureSharedRooms(in: code)
                self.reclaimPlazaPieces()
                // Self-healing: if my bedroom is missing (e.g. an older app version), create it.
                if !self.checkedBedroom, fromServer {
                    self.checkedBedroom = true
                    if !rooms.contains(where: { $0.id == GameConfig.bedroomID(for: self.uid) }) {
                        Task { try? await self.createMyBedroom(in: code) }
                    }
                }
            }
        })

        houseListeners.append(presenceRef(code).addSnapshotListener { [weak self] snap, error in
            let list = snap?.documents.map { Self.parsePresence(id: $0.documentID, $0.data(with: .estimate)) } ?? []
            Task { @MainActor in
                guard let self else { return }
                if let error { self.handle(error); return }
                self.presence = Dictionary(uniqueKeysWithValues: list.map { ($0.id, $0) })
                self.presenceChanged()
            }
        })

        // Every player's doc (Shannon, 17 Nov: gifts): mine is my wallet; everyone's `gifts` and `opened` give the gifts
        // waiting for me and the news about the ones I gave.
        houseListeners.append(playersRef(code).addSnapshotListener { [weak self] snap, error in
            let docs = snap?.documents.map { ($0.documentID, $0.data(with: .estimate)) } ?? []
            Task { @MainActor in
                guard let self else { return }
                if let error { self.handle(error); return }
                guard snap != nil else { return }
                let data = docs.first { $0.0 == self.uid }?.1
                if let data {
                    let bag = (data["bag"] as? [String: Any] ?? [:]).compactMapValues { ($0 as? NSNumber)?.intValue }
                    let next = Wallet(coins: (data["coins"] as? NSNumber)?.intValue ?? Treehouse.catalog.startCoins, bag: bag)
                    if next != self.wallet || !self.walletLoaded { self.wallet = next }
                    self.progress = PlayerProgress(data)
                    self.walletLoaded = true
                    self.progressArrived()
                    self.refundRetired()
                    self.reclaimPlazaPieces()
                    self.topUpForDemo()
                } else if !self.walletLoaded {
                    self.wallet = Wallet(coins: Treehouse.catalog.startCoins)      // first time in this house
                }
                self.walletLoaded = true
                self.applyPlayers(docs, house: code)
            }
        })

        // Everyone's XP, badges and week (for this week's stars), and the treehouse's task today.
        houseListeners.append(playersRef(code).addSnapshotListener { [weak self] snap, error in
            let list = snap?.documents.map { ($0.documentID, PlayerProgress($0.data())) } ?? []
            Task { @MainActor in
                guard let self else { return }
                if let error { self.handle(error); return }
                self.everyone = Dictionary(list, uniquingKeysWith: { a, _ in a })
                self.everyoneArrived()
            }
        })
        refreshDay()

        currentRoomID = nil
        startHeartbeat()
    }

    /// Live list of all houses I'm in (for the "My houses" list). Stays on while switching houses.
    private func listenToMyHouses() {
        guard myHousesListener == nil else { return }
        myHousesListener = housesRef.whereField("members", arrayContains: uid).addSnapshotListener { [weak self] snap, error in
            let list = snap?.documents.map { Self.parseHouse(id: $0.documentID, $0.data()) } ?? []
            Task { @MainActor in
                guard let self else { return }
                if let error { self.handle(error); return }
                self.myHouses = list.sorted { $0.name == $1.name ? $0.id < $1.id : $0.name < $1.name }
            }
        }
    }

    /// After leaving/losing a house: go to another one you're in, or back to the lobby.
    private func openAnotherHouse(except code: String) {
        if let next = myHouses.first(where: { $0.id != code }) {
            open(next.id)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.lastHouseKey)
        }
    }

    /// One items listener per room, so switching rooms is instant.
    private func listenToItems(of rooms: [Room], house code: String) {
        for room in rooms where itemListeners[room.id] == nil {
            let roomID = room.id
            itemListeners[roomID] = itemsRef(code, roomID).addSnapshotListener(includeMetadataChanges: true) { [weak self] snap, error in
                let items = snap?.documents.map { Self.parseItem(id: $0.documentID, roomID: roomID, $0.data()) } ?? []
                let fromServer = snap?.metadata.isFromCache == false
                Task { @MainActor in
                    guard let self else { return }
                    if let error { self.handle(error); return }
                    if self.itemsByRoom[roomID] != items { self.itemsByRoom[roomID] = items }
                    if roomID == GameConfig.livingRoomID { self.reclaimPlazaPieces() }
                    if fromServer { self.itemsFromServer.insert(roomID) }
                    if roomID == self.currentRoomID { self.ensureGiftNook() }
                }
            }
        }
    }

    private func close() {
        houseListeners.forEach { $0.remove() }
        itemListeners.values.forEach { $0.remove() }
        houseListeners = []
        itemListeners = [:]
        heartbeat?.cancel()
        heartbeat = nil
        house = nil
        loadingHouse = false
        coachStep = nil
        choreDone = [:]
        communityListener?.remove()
        communityListener = nil
        communityDayKey = ""
        community = nil
        dayTasks = nil
        progress = PlayerProgress()
        everyone = [:]
        levelUp = nil
        allRooms = []
        itemsByRoom = [:]
        presence = [:]
        wallet = Wallet(coins: Treehouse.catalog.startCoins)
        walletLoaded = false
        resetGifts()
    }

    // MARK: - Presence

    private func startHeartbeat() {
        heartbeat?.cancel()
        writePresence()
        heartbeat = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(GameConfig.presenceHeartbeat * 1_000_000_000))
                await self?.writePresence()
                await self?.refreshDay()
            }
        }
    }

    /// Call when the app comes back to the foreground.
    func refreshPresence() { if house != nil { writePresence(); refreshDay() } }

    private func writePresence() {
        guard let house, !uid.isEmpty else { return }
        let room = currentRoom
        let activity = room == nil ? "overview" : (decoratingNow ? "decorating" : "visiting")
        var fields: [String: Any] = [
            "name": myName,
            "roomID": room?.id ?? "",          // "" = on the house overview
            "activity": activity,
            "updatedAt": FieldValue.serverTimestamp(),
        ]
        if let myLook { fields["look"] = myLook.fields }
        presenceRef(house.id).document(uid).setData(fields, completion: report)
    }

    // MARK: - First steps (the guide card after you build or join a treehouse)

    private func coachKey(_ code: String) -> String { "coach_\(code)_\(uid)" }

    /// A new player (the guide not started yet) begins inside their own room, already furnished, not on the tree
    /// (Shannon, 16 Nov). Called as the start screens finish; HouseView tries again if the room arrives later.
    func enterOwnRoomIfNew() {
        guard coachStep == 0, currentRoomID == nil,
              let room = rooms.first(where: { $0.id == GameConfig.bedroomID(for: uid) }) else { return }
        enterRoom(room.id)
    }

    /// A treehouse you just built or moved into starts the guide (step 0: it waits for a first tap).
    private func startCoach(in code: String) {
        UserDefaults.standard.set(0, forKey: coachKey(code))
    }

    /// Move the guide on (it only ever goes forward). Step 4 closes it for good.
    func setCoachStep(_ step: Int) {
        guard let house, let current = coachStep, step > current else { return }
        if step > 3 {
            coachStep = nil
            UserDefaults.standard.removeObject(forKey: coachKey(house.id))
        } else {
            coachStep = step
            UserDefaults.standard.set(step, forKey: coachKey(house.id))
        }
    }

    /// A little thank-you from the guide.
    func reward(coins: Int) {
        guard house != nil, walletLoaded else { return }
        var next = wallet
        next.coins += coins
        saveWallet(next)
    }

    /// The café: pay coins (a glass, the ingredients). False, and nothing changes, if there aren't enough.
    @discardableResult
    func spend(coins: Int) -> Bool {
        guard coins > 0 else { return true }
        guard house != nil, walletLoaded, wallet.coins >= coins else { return false }
        var next = wallet
        next.coins -= coins
        saveWallet(next)
        return true
    }

    /// The café's glasses you've bought, kept in your wallet's bag as "cfg_<glass>" (like the spaces' "k_<id>").
    func ownsCafeGlass(_ glass: String) -> Bool { wallet.count("cfg_" + glass) > 0 }

    /// Buy a café glass: pays and keeps it for good. False if there aren't enough coins.
    @discardableResult
    func buyCafeGlass(_ glass: String, price: Int) -> Bool {
        guard house != nil, walletLoaded, wallet.coins >= price else { return false }
        var next = wallet
        next.coins -= price
        next.bag["cfg_" + glass] = 1
        saveWallet(next)
        return true
    }

    // MARK: - Gifts (Shannon, 17 Nov: drinks and bouquets from the café, given to friends; data in Model/Gifts.swift)

    /// My café basket: what I made and kept, and gifts I saved for later (oldest first). Kept in my own doc.
    @Published private(set) var cafeBag: [CafeGiftItem] = []
    /// Gifts from friends waiting in my gift nook, oldest first (not opened yet).
    @Published private(set) var giftsWaiting: [GiftRecord] = []
    /// Gifts I gave.
    @Published private(set) var giftsGiven: [GiftRecord] = []
    /// News to show right now ("Ivy had a sip of your bubble tea ♡"): one at a time, each gift's once.
    @Published private(set) var giftNewsNow: GiftNews?

    private var giftsForMe: [GiftRecord] = []
    /// Every gift anyone in the treehouse gave, to anyone (to show a friend's nook when you bring them something).
    private var allGifts: [GiftRecord] = []
    private var myOpened: [String: GiftOpening] = [:]
    /// What each player did with the gifts they got: player -> gift id -> opening.
    private var openings: [String: [String: GiftOpening]] = [:]
    private var newsQueue: [GiftNews] = []
    private var newsShowing = false
    private var nookCheckedRooms = Set<String>()

    private func resetGifts() {
        cafeBag = []
        giftsWaiting = []
        giftsGiven = []
        giftNewsNow = nil
        giftsForMe = []
        allGifts = []
        myOpened = [:]
        openings = [:]
        newsQueue = []
        nookCheckedRooms = []
        itemsFromServer = []
    }

    /// Every player's doc arrived (or changed): gifts for me, gifts I gave and what became of them, my basket.
    private func applyPlayers(_ docs: [(String, [String: Any])], house code: String) {
        guard house?.id == code || house == nil else { return }
        var forMe: [GiftRecord] = [], given: [GiftRecord] = [], opened: [String: [String: GiftOpening]] = [:], all: [GiftRecord] = []
        for (player, data) in docs {
            for (id, value) in data["gifts"] as? [String: Any] ?? [:] {
                guard let g = GiftRecord.parse(id: id, from: player, value) else { continue }
                all.append(g)
                if player == uid { given.append(g) } else if g.to == uid { forMe.append(g) }
            }
            opened[player] = (data["opened"] as? [String: Any] ?? [:]).compactMapValues { GiftOpening.parse($0) }
            if player == uid {
                let bag = (data["cafeBag"] as? [Any] ?? []).compactMap { ($0 as? String).flatMap(CafeGiftItem.fromJSON) }
                if bag != cafeBag { cafeBag = bag }
            }
        }
        giftsForMe = forMe
        allGifts = all
        openings = opened
        // What I opened on this phone counts at once, even before it's back from the server.
        myOpened.merge(opened[uid] ?? [:]) { _, server in server }
        refreshWaiting()
        given.sort { $0.at < $1.at }
        if given != giftsGiven { giftsGiven = given }
        collectGiftNews(houseCode: code)
    }

    private func refreshWaiting() {
        let list = (giftsForMe + debugGifts).filter { myOpened[$0.id] == nil }.sorted { $0.at < $1.at }
        if list != giftsWaiting { giftsWaiting = list }
    }

    /// A friend's name for gifts (the pretend friends of debug builds too).
    func giftFriendName(_ player: String) -> String {
        switch player {
        case "debug-lisa": return "Lisa"
        case "debug-jo": return "Jo"
        default: return player == uid ? myName : (house?.name(of: player) ?? "A friend")
        }
    }

    /// Everything waiting, unopened, in a friend's nook (from anyone), oldest first.
    func nookGifts(of friend: String) -> [GiftRecord] {
        allGifts.filter { $0.to == friend && openings[friend]?[$0.id] == nil }.sorted { $0.at < $1.at }
    }

    /// My gifts still waiting, unopened, in a friend's nook.
    func myGiftsWaiting(for friend: String) -> [GiftRecord] {
        giftsGiven.filter { $0.to == friend && openings[friend]?[$0.id] == nil }
    }

    /// Give something made at the café: it goes into my own doc's `gifts`, and waits in the friend's nook.
    /// It leaves my café basket in the same write.
    @discardableResult
    func sendGift(_ item: CafeGiftItem, to friend: String) -> Bool {
        guard let house, !uid.isEmpty, let json = item.json else { return false }
        let bag = cafeBag.filter { $0.id != item.id }
        cafeBag = bag
        playersRef(house.id).document(uid).updateData([
            FieldPath(["gifts", item.id]): ["to": friend, "item": json, "note": item.note, "at": FieldValue.serverTimestamp()],
            "cafeBag": bag.compactMap(\.json),
        ], completion: report)
        return true
    }

    /// Opened a gift in my nook and did something with it (`how`: sip, bite, saved, vase). It leaves the nook; the
    /// giver sees the news. Saved: it goes into my café basket.
    func openGift(_ gift: GiftRecord, how: String) {
        myOpened[gift.id] = GiftOpening(at: Date(), how: how)          // gone from the nook at once
        refreshWaiting()
        guard let house, !uid.isEmpty else { return }
        var fields: [AnyHashable: Any] = [FieldPath(["opened", gift.id]): ["at": FieldValue.serverTimestamp(), "how": how]]
        if how == "saved" {
            var bag = cafeBag.filter { $0.id != gift.item.id }
            bag.append(gift.item)
            cafeBag = bag
            fields["cafeBag"] = bag.compactMap(\.json)
        }
        playersRef(house.id).document(uid).updateData(fields, completion: report)
    }

    /// The café's basket changed (made something, kept it, gave it away).
    func saveCafeBag(_ items: [CafeGiftItem]) {
        guard let house, !uid.isEmpty, items != cafeBag else { return }
        cafeBag = items
        playersRef(house.id).document(uid).updateData(["cafeBag": items.compactMap(\.json)], completion: report)
    }

    private func newsKey(_ code: String) -> String { "giftNewsShown_\(code)_\(uid)" }

    /// News about gifts I gave that friends have opened, not shown before (remembered on the phone).
    private func collectGiftNews(houseCode code: String) {
        let shown = Set(UserDefaults.standard.stringArray(forKey: newsKey(code)) ?? [])
        var fresh: [(Date, GiftNews)] = []
        for g in giftsGiven where !shown.contains(g.id) && !newsQueue.contains(where: { $0.id == g.id }) && giftNewsNow?.id != g.id {
            guard let o = openings[g.to]?[g.id] else { continue }
            fresh.append((o.at, GiftNews(id: g.id, text: GiftNews.line(friend: giftFriendName(g.to), item: g.item, how: o.how))))
        }
        newsQueue += fresh.sorted { $0.0 < $1.0 }.map(\.1)
        pumpGiftNews()
    }

    /// One line at a time, 3.4 s each.
    private func pumpGiftNews() {
        guard !newsShowing, let house, !newsQueue.isEmpty else { return }
        let next = newsQueue.removeFirst()
        newsShowing = true
        var shown = UserDefaults.standard.stringArray(forKey: newsKey(house.id)) ?? []
        shown.append(next.id)
        UserDefaults.standard.set(Array(shown.suffix(500)), forKey: newsKey(house.id))
        giftNewsNow = next
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 3_400_000_000)
            guard let self else { return }
            self.newsShowing = false
            if self.giftNewsNow?.id == next.id { self.giftNewsNow = nil }
            self.pumpGiftNews()
        }
    }

    /// Debug builds: launch with -giftNookFakeGifts and two pretend friends have left something in your nook (new ones
    /// each launch), to try the nook with nobody else in the treehouse. Opening them writes to your own doc only.
    private lazy var debugGifts: [GiftRecord] = {
        #if DEBUG
        guard ProcessInfo.processInfo.arguments.contains("-giftNookFakeGifts") else { return [] }
        let stamp = Int(Date().timeIntervalSince1970)
        let tea = CafeDrinkLook(dk: "boba", cup: "boba_round", adds: ["blacktea", "milk", "brownsugar", "pearls"], touch: "coral")
        let drink = CafeDrink(id: "debug-gift-1-\(stamp)", name: DK.name(tea), look: tea, by: "debug-lisa", cost: 24, secret: false,
                              note: "made this one just for you ♡")
        let stems = ["rose", "rose", "babysbreath", "peony", "leaves"]
        let bouquet = CafeBouquet(id: "debug-gift-2-\(stamp)", name: FL.name(stems), look: CafeBouquetLook(stems: stems),
                                  by: "debug-jo", cost: 60, note: "")
        let fizz = DK.types["fizz"]?.demo ?? tea
        let drink2 = CafeDrink(id: "debug-gift-3-\(stamp)", name: DK.name(fizz), look: fizz, by: "debug-jo", cost: 18, secret: false,
                               note: "for a sunny day")
        // a fourth, so the glass-door nook's four places are all taken (Shannon, 18 Nov)
        let juice = DK.types["juice"]?.demo ?? tea
        let drink3 = CafeDrink(id: "debug-gift-4-\(stamp)", name: DK.name(juice), look: juice, by: "debug-lisa", cost: 14, secret: false,
                               note: "")
        return [GiftRecord(id: drink.id, from: "debug-lisa", to: uid, item: .drink(drink), note: drink.note, at: Date(timeIntervalSince1970: 1)),
                GiftRecord(id: bouquet.id, from: "debug-jo", to: uid, item: .bouquet(bouquet), note: "", at: Date(timeIntervalSince1970: 2)),
                GiftRecord(id: drink2.id, from: "debug-jo", to: uid, item: .drink(drink2), note: drink2.note, at: Date(timeIntervalSince1970: 3)),
                GiftRecord(id: drink3.id, from: "debug-lisa", to: uid, item: .drink(drink3), note: "", at: Date(timeIntervalSince1970: 4))]
        #else
        return []
        #endif
    }()

    // MARK: - The gift nook in every bedroom

    /// Every bedroom has a gift nook (Shannon, 17 Nov). When I'm in my own room and its furniture has come from the
    /// server, one is hung on the back wall if it's missing (and extra ones, from two phones at once, come down).
    private func ensureGiftNook() {
        guard let house, let roomID = currentRoomID, roomID == GameConfig.bedroomID(for: uid),
              itemsFromServer.contains(roomID), !nookCheckedRooms.contains(roomID),
              let room = allRooms.first(where: { $0.id == roomID }), canEdit(room) else { return }
        nookCheckedRooms.insert(roomID)
        let here = itemsByRoom[roomID] ?? []
        let nooks = here.filter { $0.type == ItemCatalog.giftNookID }.sorted { $0.id < $1.id }
        for extra in nooks.dropFirst() { itemsRef(house.id, roomID).document(extra.id).delete(completion: report) }
        guard nooks.isEmpty, let spot = Self.giftNookSpot(in: room, items: here) else { return }
        itemsRef(house.id, roomID).document().setData([
            "type": ItemCatalog.giftNookID,
            "surface": Surface.back.rawValue,
            "col": spot.col,
            "row": spot.row,
            "rotation": 0,
            "placedBy": uid,
            "lastEditor": myName,
            "updatedAt": FieldValue.serverTimestamp(),
        ], completion: report)
    }

    /// Where a new gift nook hangs: low on the back wall near the middle (its catalog spot) where it doesn't cover
    /// another hanging piece; otherwise any free spot on the wall.
    static func giftNookSpot(in room: Room, items: [PlacedItem]) -> GridPoint? {
        let def = ItemCatalog.giftNook
        let grid = GridLogic.grid(of: .back, in: room)
        let others = items.filter { $0.surface == .back }.compactMap { wallBox($0.definition, col: $0.col, row: $0.row) }
        let pref = def.preferredSpot ?? GridPoint(col: grid.cols / 2, row: grid.rows - 3)
        var candidates: [GridPoint] = []
        for r in 0..<grid.rows { for c in 0..<grid.cols { candidates.append(GridPoint(col: c, row: r)) } }
        candidates.sort {
            2 * pow(Double($0.col - pref.col), 2) + pow(Double($0.row - pref.row), 2)
                < 2 * pow(Double($1.col - pref.col), 2) + pow(Double($1.row - pref.row), 2)
        }
        if let spot = candidates.first(where: { p in
            guard GridLogic.canPlace(def, at: p, on: .back, room: room, items: items),
                  let box = wallBox(def, col: p.col, row: p.row) else { return false }
            return !others.contains { $0.insetBy(dx: 0.02, dy: 0.02).intersects(box) }
        }) { return spot }
        return GridLogic.freeSpot(for: def, room: room, items: items)?.0
    }

    /// A hanging piece's box on the back wall, in metres (x across from the middle, y up), as NodeFactory draws it.
    private static func wallBox(_ def: ItemDefinition, col: Int, row: Int) -> CGRect? {
        guard let image = NodeFactory.image(named: def.assetName) else { return nil }
        let w = Double(def.width), h = w * Double(image.size.height / max(image.size.width, 1))
        let g = Treehouse.grid
        let x = min(max(Treehouse.wallX(col: col), -g.wallX + w / 2), g.wallX - w / 2)
        let y = min(max(Treehouse.wallY(row: row), 0.35 + h / 2), max(0.35 + h / 2, 5.6 - h / 2))
        return CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h)
    }

    // MARK: - Firestore paths & parsing

    var housesRef: CollectionReference { db.collection(GameConfig.housesCollection) }
    private func roomsRef(_ house: String) -> CollectionReference { housesRef.document(house).collection("rooms") }
    private func itemsRef(_ house: String, _ room: String) -> CollectionReference { roomsRef(house).document(room).collection("items") }
    private func presenceRef(_ house: String) -> CollectionReference { housesRef.document(house).collection("presence") }
    func playersRef(_ house: String) -> CollectionReference { housesRef.document(house).collection("players") }
    /// The treehouse's task, one document a day ("2026-11-18").
    func dailyRef(_ house: String) -> CollectionReference { housesRef.document(house).collection("daily") }

    /// Fields every treehouse room document has.
    private func roomFields(kind: RoomKind, name: String, owner: String, view: String, order: Double) -> [String: Any] {
        [
            "kind": kind.rawValue,
            "name": name,
            "ownerID": owner,
            "theme": view,
            "gridCols": Treehouse.catalog.views[view]?.cols ?? Treehouse.grid.cols,     // the terraces: 30 x 16
            "gridRows": Treehouse.catalog.views[view]?.rows ?? Treehouse.grid.rows,
            "wallRows": GameConfig.wallRows,
            "loftRows": 0,
            "order": order,
        ]
    }

    /// Writes a room, then its starting furniture. (Two steps: the rules read the room
    /// document to check the furniture, so it has to exist first.)
    /// Your own room starts furnished with Treehouse.starterRoom (see createMyBedroom); those pieces are yours.
    /// A shared space's starting pieces belong to nobody, so they don't count as the founder's in the Shop.
    private func createRoom(_ ref: DocumentReference, fields: [String: Any], view: String, furnished: Bool = true,
                            items: [[String: Any]]? = nil) async throws {
        try await ref.setData(fields)
        let starters = items ?? (furnished ? Treehouse.starterItems(forView: view) : [])
        guard !starters.isEmpty else { return }
        let mine = (fields["ownerID"] as? String) == uid
        let batch = db.batch()
        for var item in starters {
            item["placedBy"] = mine ? uid : ""
            item["lastEditor"] = myName
            item["updatedAt"] = FieldValue.serverTimestamp()
            batch.setData(item, forDocument: ref.collection("items").document())
        }
        try await batch.commit()
    }

    private func createSharedRoom(_ shared: (id: String, view: String, name: String), order: Int, in code: String) async throws {
        try await createRoom(roomsRef(code).document(shared.id),
                             fields: roomFields(kind: .shared, name: shared.name, owner: "", view: shared.view, order: Double(order)),
                             view: shared.view)
    }

    /// Owner only: houses made before the treehouse art only have the "living" room;
    /// add the café and the reading nook once (the rules only let the owner create shared rooms).
    private func ensureSharedRooms(in code: String) {
        guard !checkedSharedRooms, roomsFromServer, let house, house.id == code, house.ownerID == uid else { return }
        checkedSharedRooms = true
        let existing = Set(allRooms.map(\.id))
        let missing = GameConfig.sharedRooms.enumerated().filter { !existing.contains($0.element.id) }
        // An older treehouse: its big deck is the plaza, which can't be resized into the terraces, so they're added
        // as their own room (it takes the plaza's place on the tree; see `rooms`).
        let plaza = allRooms.first { $0.id == GameConfig.livingRoomID && $0.theme != Treehouse.terracesView }
        let addTerraces = plaza != nil && !existing.contains(GameConfig.terracesRoomID)
        guard !missing.isEmpty || addTerraces else { return }
        Task {
            do {
                for (index, shared) in missing { try await createSharedRoom(shared, order: index, in: code) }
                if addTerraces {
                    try await createSharedRoom((GameConfig.terracesRoomID, Treehouse.terracesView, "The big deck"),
                                               order: Int(plaza?.order ?? 0), in: code)
                }
            } catch {
                handle(error)
            }
        }
    }

    /// Debug builds only (GameConfig.demoCoins): once per treehouse, coins up to the demo amount.
    private func topUpForDemo() {
        let target = GameConfig.demoCoins
        guard target > 0, walletLoaded, let house else { return }
        let key = "demoCoinsGiven_\(house.id)_\(uid)"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        guard wallet.coins < target else { return }
        var next = wallet
        next.coins = target
        saveWallet(next)
    }

    /// An older treehouse that got the terraces: pieces you had placed on the old plaza go back to your storage.
    /// (The plaza itself is only hidden; its starter furniture stays there.)
    private func reclaimPlazaPieces() {
        guard plazaReplaced, walletLoaded, let house else { return }
        let mine = (itemsByRoom[GameConfig.livingRoomID] ?? []).filter {
            $0.placedBy == uid && !reclaimedPlazaIDs.contains($0.id) && ItemCatalog.item($0.type) != nil
        }
        guard !mine.isEmpty else { return }
        var next = wallet
        for item in mine {
            reclaimedPlazaIDs.insert(item.id)
            itemsRef(house.id, GameConfig.livingRoomID).document(item.id).delete(completion: report)
            next.bag[item.type] = next.count(item.type) + 1
        }
        saveWallet(next)
        status = "The big deck is new! What you had placed there is back in your storage"
    }

    private func createMyBedroom(in code: String) async throws {
        let ref = roomsRef(code).document(GameConfig.bedroomID(for: uid))
        if try await ref.getDocument().exists { return }
        let view = try await freeBedroomView(in: code)
        try await createRoom(ref, fields: roomFields(kind: .bedroom, name: "Bedroom", owner: uid, view: view,
                                                     order: Date().timeIntervalSince1970),
                             view: view, items: Treehouse.starterRoomItems)      // the starter room, furnished
        // Your coins (and any welcome gift: none since the room starts furnished), the first time in this treehouse.
        let mine = playersRef(code).document(uid)
        let hasWallet = try await mine.getDocument().exists
        if !hasWallet {
            try await mine.setData([
                "coins": Treehouse.catalog.startCoins,
                "bag": Dictionary(uniqueKeysWithValues: GameConfig.welcomeGift.filter { ItemCatalog.item($0) != nil }.map { ($0, 1) }),
                "updatedAt": FieldValue.serverTimestamp(),
            ])
        }
    }

    /// The first bedroom picture (peach pod, cottage, basket nook) no current member is using,
    /// so every player gets their own spot on the tree.
    private func freeBedroomView(in code: String) async throws -> String {
        let views = Treehouse.bedroomViews
        let members = try await housesRef.document(code).getDocument().data()?["members"] as? [String] ?? []
        let bedrooms = try await roomsRef(code).whereField("kind", isEqualTo: RoomKind.bedroom.rawValue).getDocuments()
        let used = Set(bedrooms.documents.compactMap { doc -> String? in
            let owner = doc.data()["ownerID"] as? String ?? ""
            return owner != uid && members.contains(owner) ? doc.data()["theme"] as? String : nil
        })
        if let free = views.first(where: { !used.contains($0) }) { return free }
        return views[(members.firstIndex(of: uid) ?? 0) % max(views.count, 1)]
    }

    nonisolated private static func parseHouse(id: String, _ d: [String: Any]) -> House {
        House(id: id,
              name: d["name"] as? String ?? "Maple Tree",
              ownerID: d["ownerID"] as? String ?? "",
              members: d["members"] as? [String] ?? [],
              memberNames: d["memberNames"] as? [String: String] ?? [:],
              maxPlayers: d["maxPlayers"] as? Int ?? GameConfig.defaultMaxPlayers,
              treeBg: Treehouse.treeBackground(d["treeBg"] as? String).id)
    }

    nonisolated private static func parseRoom(id: String, _ d: [String: Any]) -> Room? {
        guard let kind = RoomKind(rawValue: d["kind"] as? String ?? "") else { return nil }
        return Room(id: id,
                    kind: kind,
                    ownerID: d["ownerID"] as? String ?? "",
                    name: d["name"] as? String ?? "Room",
                    theme: d["theme"] as? String ?? "",
                    grid: GridSize(cols: d["gridCols"] as? Int ?? Treehouse.grid.cols, rows: d["gridRows"] as? Int ?? Treehouse.grid.rows),
                    wallRows: d["wallRows"] as? Int ?? GameConfig.wallRows,
                    loftRows: d["loftRows"] as? Int ?? 0,
                    order: d["order"] as? Double ?? Double(d["order"] as? Int ?? 0),
                    space: d["space"] as? String ?? "",
                    editors: d["editors"] as? [String] ?? [],
                    blocked: d["blocked"] as? [String] ?? [])
    }

    nonisolated private static func parseItem(id: String, roomID: String, _ d: [String: Any]) -> PlacedItem {
        PlacedItem(id: id,
                   roomID: roomID,
                   type: d["type"] as? String ?? "unknown",
                   surface: Surface(rawValue: d["surface"] as? String ?? "") ?? .floor,
                   col: d["col"] as? Int ?? 0,
                   row: d["row"] as? Int ?? 0,
                   rotation: d["rotation"] as? Int ?? 0,
                   placedBy: d["placedBy"] as? String ?? "",
                   lastEditor: d["lastEditor"] as? String ?? "")
    }

    nonisolated private static func parsePresence(id: String, _ d: [String: Any]) -> PlayerPresence {
        PlayerPresence(id: id,
                       name: d["name"] as? String ?? "Player",
                       roomID: d["roomID"] as? String ?? "",
                       activity: d["activity"] as? String ?? "",
                       updatedAt: (d["updatedAt"] as? Timestamp)?.dateValue() ?? .distantPast,
                       look: AvatarLook(fields: d["look"]))
    }

    // MARK: - Helpers

    private static let lastHouseKey = "lastHouse"

    /// 4 digits, e.g. "0482".
    private static func makeCode() -> String {
        String(format: "%04d", Int.random(in: 0...9999))
    }

    /// Completion handler for fire-and-forget writes.
    nonisolated func report(_ error: Error?) {
        guard let error else { return }
        Task { @MainActor in self.handle(error) }
    }

    func handle(_ error: Error) {
        Haptics.error()
        Sound.play("ui_error")
        let ns = error as NSError
        if ns.domain == FirestoreErrorDomain, ns.code == 7 {            // PERMISSION_DENIED
            status = "Permission denied (are the new firestore.rules published? README Step 3)"
        } else if ns.domain == AuthErrorDomain, ns.code == 17006 {      // operationNotAllowed
            status = "Anonymous sign-in is off (README Step 3)"
        } else {
            status = "Error: \(error.localizedDescription)"
        }
        print("Firebase error:", error)
    }
}

extension Timestamp: GiftTimestamp {
    var date: Date { dateValue() }
}
