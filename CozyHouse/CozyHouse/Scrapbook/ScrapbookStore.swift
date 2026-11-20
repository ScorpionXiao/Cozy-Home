import Foundation
import UIKit
import FirebaseFirestore

// The scrapbook (Mia, 18 Nov): draw on a piece of paper on the big deck, stick on your housemates' heads, then give
// it to someone or pin it to the noticeboard.
//
// Firestore (rules: the "Scrapbook" part of firestore.rules):
//
//   cozyHouses/{CODE}/drawings/{id}    by, image (JPEG bytes), at (server time), place: "board" | "nook",
//                                      to (nook: whose gift nook; board: ""), note, opened, savedBy: [uid]
//   cozyHouses/{CODE}/keepsakes/{id}   owner, by, image (JPEG bytes), savedAt, hung
//
// A drawing on the noticeboard or in a gift nook fades 72 hours after it got there (it's hidden at once and deleted
// by whoever's app sees it next), unless someone saves it: saving makes a keepsake, their own copy, which never
// fades. A keepsake can hang in its owner's room, be pinned up again (a new 72 hours on the board) or be given away.
// Saving from the noticeboard leaves the page up until its time is up; saving from your gift nook takes it out of the
// nook (like "Save for later" for a drink in the café sim).

struct ScrapDrawing: Identifiable, Equatable {
    let id: String
    let by: String
    let image: Data
    let at: Date
    let place: String           // "board" | "nook"
    let to: String              // nook: the gift nook's owner
    let note: String
    let opened: Bool
    let savedBy: [String]

    /// How long a drawing stays up (the noticeboard) or waits (a gift nook) unless someone saves it.
    static let lifetime: TimeInterval = 72 * 60 * 60

    var expires: Date { at.addingTimeInterval(Self.lifetime) }
    var hoursLeft: Double { max(0, expires.timeIntervalSinceNow / 3600) }
}

struct ScrapKeepsake: Identifiable, Equatable {
    let id: String
    let owner: String
    let by: String
    let image: Data
    let savedAt: Date
    let hung: Bool
}

/// A drawing on its way to a housemate's gift nook: you're taken to their room carrying it, and their nook glows.
struct ScrapCarry: Equatable {
    let image: Data
    let to: String
    let keepsakeID: String?     // given from your things: it leaves them once it's in the nook
}

@MainActor
final class ScrapbookStore: ObservableObject {
    /// Pages on the noticeboard and drawings in gift nooks that haven't faded yet, oldest first.
    @Published private(set) var drawings: [ScrapDrawing] = []
    /// Everyone's keepsakes (hung ones show in their owner's room for visitors too).
    @Published private(set) var keepsakes: [ScrapKeepsake] = []
    /// A drawing you're taking to someone.
    @Published var carry: ScrapCarry?
    /// Noticeboard pages I've already looked at (the tag on the deck turns orange for new ones).
    @Published private(set) var seenBoard: Set<String> = []

    private var code: String?
    private var uid = ""
    private weak var store: HouseStore?
    private var listeners: [ListenerRegistration] = []
    private var allDrawings: [ScrapDrawing] = []
    private var deleting = Set<String>()
    private var ticker: Task<Void, Never>?
    private lazy var db = Firestore.firestore()

    // MARK: - Opening a treehouse

    /// Call whenever the open treehouse (or the player) changes.
    func open(house code: String?, uid: String, store: HouseStore) {
        self.store = store
        guard code != self.code || uid != self.uid else { return }
        listeners.forEach { $0.remove() }
        listeners = []
        ticker?.cancel()
        ticker = nil
        allDrawings = []
        drawings = []
        keepsakes = []
        carry = nil
        deleting = []
        self.code = code
        self.uid = uid
        guard let code, !uid.isEmpty else { return }
        seenBoard = Set(UserDefaults.standard.stringArray(forKey: seenKey(code)) ?? [])

        listeners.append(drawingsRef(code).addSnapshotListener { [weak self] snap, error in
            let list = snap?.documents.compactMap { Self.parseDrawing(id: $0.documentID, $0.data(with: .estimate)) } ?? []
            Task { @MainActor in
                guard let self, self.code == code else { return }
                if let error { self.handle(error); return }
                self.allDrawings = list.sorted { $0.at < $1.at }
                self.prune()
            }
        })
        listeners.append(keepsakesRef(code).addSnapshotListener { [weak self] snap, error in
            let list = snap?.documents.compactMap { Self.parseKeepsake(id: $0.documentID, $0.data(with: .estimate)) } ?? []
            Task { @MainActor in
                guard let self, self.code == code else { return }
                if let error { self.handle(error); return }
                self.keepsakes = list.sorted { $0.savedAt < $1.savedAt }
            }
        })
        // Things fade while the app is open too: look again every minute.
        ticker = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 60_000_000_000)
                self?.prune()
            }
        }
    }

    /// Hide what has faded, and delete it from Firestore (anyone in the house may, once its 72 hours are up).
    private func prune() {
        let now = Date()
        let live = allDrawings.filter { $0.expires > now }
        if live != drawings { drawings = live }
        guard let code else { return }
        for d in allDrawings where d.expires <= now && !deleting.contains(d.id) {
            deleting.insert(d.id)
            drawingsRef(code).document(d.id).delete { _ in }       // someone else's app may have got there first
        }
    }

    // MARK: - What the rooms show

    var boardPages: [ScrapDrawing] { drawings.filter { $0.place == "board" } }

    func gifts(for owner: String) -> [ScrapDrawing] { drawings.filter { $0.place == "nook" && $0.to == owner } }

    func myThings() -> [ScrapKeepsake] { keepsakes.filter { $0.owner == uid } }

    /// The extra things a room draws: the pile and the noticeboard's tag on the big deck; the gift nook and hung
    /// drawings in a bedroom.
    func extras(for room: Room) -> RoomExtras {
        var extras = RoomExtras()
        if room.kind == .shared, Treehouse.roomInfo(forView: Treehouse.viewID(for: room))?.id == "deck" {
            extras.scrapbook = true
            let pages = boardPages
            extras.board = BoardTag(pages: pages.count,
                                    fresh: pages.filter { $0.by != uid && !seenBoard.contains($0.id) }.count)
        } else if room.kind == .bedroom {
            let owner = room.ownerID
            // One gift nook per room (Shannon, 19 Nov): the scrapbook's striped one (the old nook picture) is gone;
            // drawings go into the glass-door gift nook, which HouseView sends to the scrapbook's nook screen.
            extras.hung = keepsakes.filter { $0.owner == owner && $0.hung }.suffix(RoomExtras.wallSpots.count)
                .map { HungDrawing(id: $0.id, image: $0.image) }
        }
        return extras
    }

    // MARK: - What the player did (from the scrapbook page)

    func pin(_ image: Data) {
        guard let code else { return }
        _ = drawingsRef(code).addDocument(data: [
            "by": uid, "image": image, "at": FieldValue.serverTimestamp(), "place": "board", "to": "",
            "note": "", "opened": false, "savedBy": [String](),
        ], completion: report)
    }

    func startCarry(_ image: Data, to: String, keepsakeID: String?) {
        carry = ScrapCarry(image: image, to: to, keepsakeID: keepsakeID)
    }

    /// The drawing you carried is in their nook (the blind closed on it). Returns whose nook it was.
    @discardableResult
    func deliver(note: String) -> String? {
        guard let code, let c = carry else { return nil }
        _ = drawingsRef(code).addDocument(data: [
            "by": uid, "image": c.image, "at": FieldValue.serverTimestamp(), "place": "nook", "to": c.to,
            "note": String(note.prefix(80)), "opened": false, "savedBy": [String](),
        ], completion: report)
        if let k = c.keepsakeID { keepsakesRef(code).document(k).delete(completion: report) }
        carry = nil
        return c.to
    }

    func markOpened(_ id: String) {
        guard let code else { return }
        drawingsRef(code).document(id).updateData(["opened": true], completion: report)
    }

    /// Saved from your gift nook: it becomes yours to keep (hung up straight away if `hang`) and leaves the nook.
    func keep(_ id: String, hang: Bool) {
        guard let code, let d = allDrawings.first(where: { $0.id == id }) else { return }
        addKeepsake(image: d.image, by: d.by, hung: hang)
        drawingsRef(code).document(id).delete(completion: report)
    }

    /// Saved from the noticeboard: a copy for you; the page stays up until its time is up.
    func saveCopy(_ id: String) {
        guard let code, let d = allDrawings.first(where: { $0.id == id }) else { return }
        addKeepsake(image: d.image, by: d.by, hung: false)
        drawingsRef(code).document(id).updateData(["savedBy": FieldValue.arrayUnion([uid])], completion: report)
    }

    func setHung(_ id: String, _ hung: Bool) {
        guard let code else { return }
        keepsakesRef(code).document(id).updateData(["hung": hung], completion: report)
    }

    func pinKeepsake(_ id: String) {
        guard let k = keepsakes.first(where: { $0.id == id }) else { return }
        pin(k.image)
    }

    func keepsake(_ id: String) -> ScrapKeepsake? { keepsakes.first { $0.id == id } }

    func markBoardSeen() {
        guard let code else { return }
        seenBoard.formUnion(boardPages.map(\.id))
        let live = Set(allDrawings.map(\.id))
        UserDefaults.standard.set(Array(seenBoard.intersection(live)), forKey: seenKey(code))
    }

    private func addKeepsake(image: Data, by: String, hung: Bool) {
        guard let code else { return }
        _ = keepsakesRef(code).addDocument(data: [
            "owner": uid, "by": by, "image": image, "savedAt": FieldValue.serverTimestamp(), "hung": hung,
        ], completion: report)
    }

    // MARK: - Firestore

    private func drawingsRef(_ code: String) -> CollectionReference {
        db.collection(GameConfig.housesCollection).document(code).collection("drawings")
    }

    private func keepsakesRef(_ code: String) -> CollectionReference {
        db.collection(GameConfig.housesCollection).document(code).collection("keepsakes")
    }

    private func seenKey(_ code: String) -> String { "scrapSeen_\(code)_\(uid)" }

    nonisolated private static func parseDrawing(id: String, _ d: [String: Any]) -> ScrapDrawing? {
        guard let image = d["image"] as? Data, let by = d["by"] as? String else { return nil }
        return ScrapDrawing(id: id, by: by, image: image,
                            at: (d["at"] as? Timestamp)?.dateValue() ?? Date(),
                            place: d["place"] as? String ?? "board",
                            to: d["to"] as? String ?? "",
                            note: d["note"] as? String ?? "",
                            opened: d["opened"] as? Bool ?? false,
                            savedBy: d["savedBy"] as? [String] ?? [])
    }

    nonisolated private static func parseKeepsake(id: String, _ d: [String: Any]) -> ScrapKeepsake? {
        guard let image = d["image"] as? Data, let owner = d["owner"] as? String else { return nil }
        return ScrapKeepsake(id: id, owner: owner, by: d["by"] as? String ?? owner, image: image,
                             savedAt: (d["savedAt"] as? Timestamp)?.dateValue() ?? Date(),
                             hung: d["hung"] as? Bool ?? false)
    }

    private nonisolated func report(_ error: Error?) {
        guard let error else { return }
        Task { @MainActor in self.handle(error) }
    }

    private func handle(_ error: Error) {
        let ns = error as NSError
        print("Scrapbook: Firebase error:", error)
        if ns.domain == FirestoreErrorDomain, ns.code == 7 {            // PERMISSION_DENIED
            store?.status = "The scrapbook needs the new firestore.rules (publish them in the Firebase console)"
        } else {
            store?.status = "Scrapbook: \(error.localizedDescription)"
        }
    }
}

// MARK: - What a room draws for the scrapbook (handed to RoomScene in its snapshot)

struct RoomExtras: Equatable {
    var scrapbook = false               // the pile of papers and crayons on the big deck's floor
    var board: BoardTag?                // the noticeboard's tag: how many pages, how many new
    var nook: NookTag?                  // a bedroom's gift nook on the trunk
    var hung: [HungDrawing] = []        // saved drawings hung in a bedroom

    /// Where hung drawings go on the trunk (or a space's back wall): x, y of their middle in metres on the back
    /// wall, then width and height. Clear of the starter shelf (x 0, y 2.9) and the gift nook.
    static let wallSpots: [(x: Double, y: Double, w: Double, h: Double)] = [
        (-0.78, 2.15, 0.42, 0.52), (0.82, 2.65, 0.42, 0.52), (-0.8, 1.35, 0.36, 0.45),
    ]
}

struct BoardTag: Equatable {
    var pages: Int
    var fresh: Int
}

struct NookTag: Equatable {
    var waiting: Int            // unopened drawings for you (your own nook)
    var glow: Bool              // you're carrying a drawing to this nook
}

struct HungDrawing: Equatable {
    let id: String
    let image: Data
}
