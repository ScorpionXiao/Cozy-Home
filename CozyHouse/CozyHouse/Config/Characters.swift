import Foundation

/// The five characters a player can choose from (Shannon, 14 Nov: the creator was too fiddly, and a character put
/// together from layers lost its face walking away and flipped its hair walking left).
///
/// Each one is drawn four times, so it turns properly as it walks: Assets.xcassets/Players/ch_<id>_<view>.
/// All four pictures of a character are the same height with the feet on the bottom edge.
/// They're cut from ChatGPT's turnaround sheets by ios-dev-class-final/tools/cut_characters.py.
struct PlayerCharacter: Identifiable, Equatable {
    let id: String
    let name: String            // shown under the tile in the picker, and read by VoiceOver

    enum View: String { case front, back, left, right }

    func picture(_ view: View) -> String { "ch_\(id)_\(view.rawValue)" }
}

enum Characters {
    static let all: [PlayerCharacter] = [
        PlayerCharacter(id: "bob", name: "Clip"),
        PlayerCharacter(id: "bun", name: "Bun"),
        PlayerCharacter(id: "curly", name: "Curls"),
        PlayerCharacter(id: "wave", name: "Overalls"),
        PlayerCharacter(id: "stripe", name: "Stripes"),
    ].filter { NodeFactory.image(named: $0.picture(.front)) != nil || $0.id != "stripe" }

    static func named(_ id: String?) -> PlayerCharacter? {
        guard let id else { return nil }
        return all.first { $0.id == id }
    }

    /// For a player whose choice hasn't arrived yet, or who made a character before the five existed:
    /// one of the five by their place in the house, so everyone is still drawn with all four views.
    static func forMember(index: Int) -> PlayerCharacter {
        all[((index % all.count) + all.count) % all.count]
    }
}
