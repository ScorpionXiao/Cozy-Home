import Foundation

/// The ten Activities mini-games, as designed in the HTML game (TreehouseV3/class-demo-v3.html; Mia's chores, 14 Nov).
/// Their names, coins and words come from Minigames/minigames.json, and the games themselves run from
/// Minigames/minigames.html (see MiniGameView). Both are made by Shannon's ios-dev-class-final/tools/make_minigames.py:
/// run it again after the games change in the HTML.
struct Minigame: Decodable, Identifiable, Hashable {
    let id: String
    let name: String
    let room: String            // deck | pod | cafe | nook: where the chore turns up
    let reward: Int             // coins
    let short: String
    let hint: String
    let todo: String            // "Mopping needs doing"
    let doneStatus: String      // "The deck is sparkling"
    let doneTitle: String
    let notif: [String]
}

enum Minigames {
    static let all: [Minigame] = {
        struct File: Decodable { let games: [Minigame] }
        guard let url = Bundle.main.url(forResource: "minigames", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(File.self, from: data) else {
            print("Activities: minigames.json is missing from the app bundle (CozyHouse/Minigames)")
            return []
        }
        return file.games
    }()

    static func game(_ id: String) -> Minigame? { all.first { $0.id == id } }
}

/// One chore: a mini-game in a particular room. Shared rooms' chores are for everyone, your own room's are yours,
/// and in each friend's room you can water their plant for them (as "Water Jo's plant" in the HTML game).
/// Each player does their own chores (the state is kept on the phone, per treehouse), and a done chore comes back
/// a few hours later or the next morning (ChoreClock).
struct Chore: Identifiable, Hashable {
    let id: String              // "mop", or "plant_<friend's id>"
    let game: Minigame
    let roomID: String
    var name: String
    var todo: String
    var hint: String? = nil     // the game's own words unless set
    var doneTitle: String? = nil
    var doneStatus: String

    var reward: Int { game.reward }

    /// What the web view is given: "#<game>[&hint=…&title=…]".
    var gameSpec: String {
        var spec = "#" + game.id
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: " -_.!~*'()?,"))
        if let hint, let h = hint.addingPercentEncoding(withAllowedCharacters: allowed) { spec += "&hint=" + h }
        if let doneTitle, let t = doneTitle.addingPercentEncoding(withAllowedCharacters: allowed) { spec += "&title=" + t }
        return spec
    }
}
