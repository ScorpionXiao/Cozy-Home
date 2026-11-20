import Foundation

// Gifts between players (Shannon, 17 Nov): a drink or a bouquet made at the café, given to a friend, waits in their
// gift nook until they open it. Everything lives in the players' own wallet documents, so the rules don't change:
//
//   cozyHouses/{CODE}/players/{uid}
//     gifts.{giftId}   {to: uid, item: "<CafeGiftItem as JSON>", note, at}     written by the giver, in their own doc
//     opened.{giftId}  {at, how: "sip" | "bite" | "saved" | "vase"}             written by the receiver, in their own doc
//     cafeBag          ["<CafeGiftItem as JSON>", ...]                          your café basket (Keep, Save for later)
//
// Everyone in the treehouse can read every player's doc, so the giver finds out what happened to a gift (news) and
// the receiver finds what's waiting for them, without anyone writing to someone else's doc.

/// A gift someone gave someone (one entry of a player's `gifts` map).
struct GiftRecord: Identifiable, Equatable {
    let id: String              // the gift's id: the item's own id
    let from: String            // the giver (whose doc it's in)
    let to: String
    let item: CafeGiftItem
    let note: String
    let at: Date

    /// Reads one `gifts` entry; nil if it can't be read (from a newer app version, say).
    static func parse(id: String, from: String, _ value: Any?) -> GiftRecord? {
        guard let d = value as? [String: Any], let to = d["to"] as? String,
              let json = d["item"] as? String, let item = CafeGiftItem.fromJSON(json) else { return nil }
        let at = (d["at"] as? GiftTimestamp)?.date ?? Date()
        return GiftRecord(id: id, from: from, to: to, item: item, note: d["note"] as? String ?? item.note, at: at)
    }
}

/// What the receiver did with a gift (one entry of their `opened` map).
struct GiftOpening: Equatable {
    let at: Date
    let how: String             // sip | bite | saved | vase

    static func parse(_ value: Any?) -> GiftOpening? {
        guard let d = value as? [String: Any], let how = d["how"] as? String else { return nil }
        return GiftOpening(at: (d["at"] as? GiftTimestamp)?.date ?? Date(), how: how)
    }
}

/// Firestore's Timestamp, without importing Firebase here (HouseStore makes it conform).
protocol GiftTimestamp { var date: Date { get } }

/// A line for the giver: what a friend did with their gift, shown once as a toast.
struct GiftNews: Identifiable, Equatable {
    let id: String              // the gift's id (each gift's news is shown once)
    let text: String

    /// "Ivy had a sip of your bubble tea ♡", "Ivy is keeping your rose bouquet ♡"…
    static func line(friend: String, item: CafeGiftItem, how: String) -> String {
        let thing = item.lowerName
        switch how {
        case "sip": return "\(friend) had a sip of your \(thing)\u{00A0}♡"
        case "bite": return "\(friend) had a bite of your \(thing)\u{00A0}♡"
        case "vase": return "\(friend) put your \(thing) in water\u{00A0}♡"
        default:
            return item.kind == "flowers" ? "\(friend) is keeping your \(thing)\u{00A0}♡"
                                          : "\(friend) saved your \(thing) for later\u{00A0}♡"
        }
    }
}

extension CafeGiftItem {
    /// The item as one JSON string (how gifts and the basket are stored).
    var json: String? {
        guard let data = try? JSONEncoder().encode(self) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func fromJSON(_ s: String) -> CafeGiftItem? {
        guard let data = s.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(CafeGiftItem.self, from: data)
    }

    /// Its name in a sentence: "bubble tea", but a secret recipe keeps its capitals ("Peach Celebration").
    var lowerName: String {
        if case .drink(let d) = self, d.secret { return d.name }
        return name.lowercased()
    }
}
