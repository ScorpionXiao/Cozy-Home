import Foundation

/// Tasks, XP and badges (Rumik, 18 Nov: the "Cosy Home: Tasks, XP & Achievements" doc).
///
/// Every chore pays its coins as before and also some XP. XP raises your level, and your level unlocks furniture in the
/// Shop. The big deck's task board has three personal tasks a day, one task for the whole treehouse, your badges and
/// this week's stars. All the numbers to tune are here; HouseStore+Progression.swift does the bookkeeping.
enum Progression {

    // MARK: - XP and levels

    /// XP from a chore: a fifth of its coins (the chores pay 50-65 coins, so 10-13 XP). Watering a friend's plant
    /// pays half as much again, to reward helping out.
    static func xp(forChore chore: Chore) -> Int {
        let base = max(1, Int((Double(chore.reward) / 5).rounded()))
        return isHelp(chore) ? Int((Double(base) * 1.5).rounded()) : base
    }

    /// A chore done for a friend ("Water Jo's plant").
    static func isHelp(_ chore: Chore) -> Bool { chore.id.hasPrefix("plant_") }

    static let taskXP = 20, taskCoins = 50              // one personal daily task
    static let allTasksXP = 30, allTasksCoins = 100     // all three done
    static let communityXP = 40, communityCoins = 120   // the treehouse's task, for everyone who helped
    static let badgeXP = 50
    /// One save may add at most this much XP (firestore.rules checks the same number).
    static let maxXPPerSave = 300

    /// XP from `level` to the next: 60, 80, 100… (20 more each level) up to level 10, then 300 each.
    static func xpToNext(from level: Int) -> Int { level >= 10 ? 300 : 60 + 20 * (level - 1) }

    /// Total XP to reach `level` (level 1 = 0, level 2 = 60, level 10 = 1260).
    static func xpFor(level: Int) -> Int {
        var total = 0
        var l = 1
        while l < level { total += xpToNext(from: l); l += 1 }
        return total
    }

    static func level(for xp: Int) -> Int {
        var l = 1
        var need = xpToNext(from: 1)
        while xp >= need && l < 999 { l += 1; need += xpToNext(from: l) }
        return l
    }

    /// How far into the current level: XP so far, and XP this level needs.
    static func inLevel(_ xp: Int) -> (have: Int, need: Int) {
        let l = level(for: xp)
        return (xp - xpFor(level: l), xpToNext(from: l))
    }

    // MARK: - Days and weeks

    /// Daily tasks and the treehouse's task start fresh at 4 am (the phone's own time), so playing late isn't cut off.
    static let dayStartHour = 4

    /// "2026-11-18": the day as the task board counts it (before 4 am is still yesterday).
    static func dayKey(_ now: Date = Date()) -> String {
        let shifted = now.addingTimeInterval(-Double(dayStartHour) * 3600)
        let c = Calendar.current.dateComponents([.year, .month, .day], from: shifted)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// "2026-W47": the week this week's stars count (Monday 4 am to Monday 4 am).
    static func weekKey(_ now: Date = Date()) -> String {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .current
        let shifted = now.addingTimeInterval(-Double(dayStartHour) * 3600)
        let c = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: shifted)
        return String(format: "%04d-W%02d", c.yearForWeekOfYear ?? 0, c.weekOfYear ?? 0)
    }

    static func lastWeekKey(_ now: Date = Date()) -> String { weekKey(now.addingTimeInterval(-7 * 24 * 3600)) }

    /// When the next day's tasks turn up.
    static func nextDayStart(after now: Date = Date()) -> Date {
        let calendar = Calendar.current
        let today = calendar.date(bySettingHour: dayStartHour, minute: 0, second: 0, of: now) ?? now
        return today > now ? today : (calendar.date(byAdding: .day, value: 1, to: today) ?? now.addingTimeInterval(86400))
    }

    // MARK: - Furniture unlocks

    /// Each Shop aisle opens its 3 cheapest pieces at level 1. The rest unlock from level 2 to `lastUnlockLevel`,
    /// cheapest first, spread over the levels so most level-ups open something in most aisles. A piece can be set by
    /// hand with "unlock": N in treehouse_catalog.json. Furniture you already own or placed is never locked; only
    /// buying waits for the level.
    static let openPerAisle = 3
    static let lastUnlockLevel = 10

    static let unlockLevels: [String: Int] = {
        var result: [String: Int] = [:]
        func set(_ id: String, _ level: Int) { result[id] = min(result[id] ?? Int.max, level) }
        for aisle in ItemCatalog.aisles {
            let byPrice = aisle.items.enumerated()
                .sorted { $0.element.price == $1.element.price ? $0.offset < $1.offset : $0.element.price < $1.element.price }
                .map(\.element)
            for def in byPrice.prefix(openPerAisle) { set(def.id, 1) }
            let locked = Array(byPrice.dropFirst(openPerAisle))
            let span = lastUnlockLevel - 1                      // levels 2...10
            for (k, def) in locked.enumerated() { set(def.id, 2 + k * span / max(locked.count, 1)) }
        }
        for (id, piece) in Treehouse.catalog.pieces {
            if let level = piece.unlock { result[id] = max(1, level) }
        }
        return result
    }()

    static func unlockLevel(of def: ItemDefinition) -> Int { unlockLevels[def.id] ?? 1 }

    /// Pieces that open at exactly this level (for the level-up card and the Shop's "New").
    static func newPieces(at level: Int) -> [ItemDefinition] {
        ItemCatalog.all.filter { unlockLevel(of: $0) == level }
    }

    // MARK: - Seeded picks (the same on every phone for the same day)

    /// FNV-1a: a stable hash (Swift's own hashValue changes every launch).
    static func seed(_ text: String) -> UInt64 {
        var h: UInt64 = 0xcbf29ce484222325
        for b in text.utf8 { h ^= UInt64(b); h = h &* 0x100000001b3 }
        return h
    }
}

/// A small seeded random number generator (SplitMix64), so a day's draw is the same on every phone.
struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64
    init(_ text: String) { state = Progression.seed(text) }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

// MARK: - Personal daily tasks

/// Something a player can do for a personal task.
enum TaskEvent {
    case chore(Chore)
    case visitFriend          // walked into a friend's room
    case together             // in the same room as a friend who's online
}

struct DailyTask: Identifiable {
    enum Kind: Int { case easy, medium, social }

    let id: String
    let title: String
    let kind: Kind
    let target: Int
    /// Only drawn when the treehouse has this room ("cafe", "nook"), or friends (`needsFriend`).
    var needsRoom: String? = nil
    var needsFriend = false
    let counts: (TaskEvent) -> Bool

    static func games(_ ids: Set<String>) -> (TaskEvent) -> Bool {
        { event in
            if case .chore(let chore) = event { return ids.contains(chore.game.id) && !Progression.isHelp(chore) }
            return false
        }
    }

    static let anyChore: (TaskEvent) -> Bool = { event in
        if case .chore = event { return true }
        return false
    }

    static let pool: [DailyTask] = [
        DailyTask(id: "chores2", title: "Do 2 chores", kind: .easy, target: 2, counts: anyChore),
        DailyTask(id: "bed", title: "Make your bed", kind: .easy, target: 1, counts: games(["bed"])),
        DailyTask(id: "plant", title: "Water your plant", kind: .easy, target: 1, counts: games(["plant"])),
        DailyTask(id: "laundry", title: "Fold your laundry", kind: .easy, target: 1, counts: games(["laundry"])),
        DailyTask(id: "deck", title: "Clean the big deck", kind: .medium, target: 1, counts: games(["mop", "leaves"])),
        DailyTask(id: "lights", title: "Fix the fairy lights", kind: .medium, target: 1, counts: games(["lights"])),
        DailyTask(id: "cafe", title: "Help in the café", kind: .medium, target: 1, needsRoom: "cafe",
                  counts: games(["dishes", "order"])),
        DailyTask(id: "nook", title: "Tidy the reading nook", kind: .medium, target: 1, needsRoom: "nook",
                  counts: games(["books", "bunnies"])),
        DailyTask(id: "chores4", title: "Do 4 chores", kind: .medium, target: 4, counts: anyChore),
        DailyTask(id: "help", title: "Help a friend", kind: .social, target: 1, needsFriend: true, counts: { event in
            if case .chore(let chore) = event { return Progression.isHelp(chore) }
            return false
        }),
        DailyTask(id: "visit", title: "Visit a friend's room", kind: .social, target: 1, needsFriend: true, counts: { event in
            if case .visitFriend = event { return true }
            return false
        }),
        DailyTask(id: "together", title: "Hang out with a friend", kind: .social, target: 1, needsFriend: true, counts: { event in
            if case .together = event { return true }
            return false
        }),
    ]

    static func task(_ id: String) -> DailyTask? { pool.first { $0.id == id } }

    /// Today's three: one easy, one medium, one social (a second medium for someone living alone).
    static func draw(day: String, house: String, uid: String, rooms: Set<String>, hasFriends: Bool) -> [String] {
        var rng = SeededRandom("\(day)|\(house)|\(uid)")
        let usable = pool.filter { ($0.needsRoom.map { rooms.contains($0) } ?? true) && (!$0.needsFriend || hasFriends) }
        var picked: [String] = []
        for kind in [Kind.easy, Kind.medium, hasFriends ? Kind.social : Kind.medium] {
            let choices = usable.filter { $0.kind == kind && !picked.contains($0.id) }
            if let one = choices.randomElement(using: &rng) { picked.append(one.id) }
        }
        return picked
    }

    /// Another task of the same kind for "Swap".
    static func swap(_ id: String, keeping: [String], day: String, uid: String, rooms: Set<String>, hasFriends: Bool) -> String? {
        guard let old = task(id) else { return nil }
        var rng = SeededRandom("swap|\(day)|\(uid)|\(id)")
        let choices = pool.filter {
            $0.kind == old.kind && !keeping.contains($0.id) && ($0.needsRoom.map { rooms.contains($0) } ?? true)
                && (!$0.needsFriend || hasFriends)
        }
        return choices.randomElement(using: &rng)?.id
    }
}

/// One player's tasks for one day, kept on the phone (like the chores), per treehouse.
struct DayTasks: Codable, Equatable {
    var day: String
    var tasks: [String]
    var progress: [String: Int] = [:]
    var collected: [String] = []
    var swapped = false
    var bonusCollected = false

    func count(_ id: String) -> Int { progress[id] ?? 0 }
    func isDone(_ id: String) -> Bool { count(id) >= (DailyTask.task(id)?.target ?? 1) }
    func isCollected(_ id: String) -> Bool { collected.contains(id) }
    var allDone: Bool { !tasks.isEmpty && tasks.allSatisfy(isDone) }
    /// Done tasks (and the all-three bonus) not collected yet.
    var waiting: Int { tasks.filter { isDone($0) && !isCollected($0) }.count + (allDone && !bonusCollected ? 1 : 0) }
}

// MARK: - The treehouse's task (one a day, everyone together)

struct CommunityTask: Identifiable {
    enum Kind { case chores(Set<String>?), sharedRooms, everyone }

    let id: String
    let title: String
    let kind: Kind
    /// Goal for 1, 2 and 3 players (unused for sharedRooms and everyone).
    var goals: [Int] = []

    static let pool: [CommunityTask] = [
        CommunityTask(id: "house", title: "The house does %d chores", kind: .chores(nil), goals: [4, 7, 10]),
        CommunityTask(id: "deck", title: "%d chores on the big deck", kind: .chores(["mop", "leaves", "lights"]),
                      goals: [2, 4, 6]),
        CommunityTask(id: "cafe", title: "%d chores in the café", kind: .chores(["dishes", "order"]), goals: [2, 3, 5]),
        CommunityTask(id: "rooms", title: "A chore in every shared room", kind: .sharedRooms),
        CommunityTask(id: "everyone", title: "Everyone does a chore", kind: .everyone),
    ]

    static func task(_ id: String) -> CommunityTask? { pool.first { $0.id == id } }

    func text(goal: Int) -> String { title.contains("%d") ? String(format: title, goal) : title }

    /// Does this chore move the bar?
    func counts(_ chore: Chore) -> Bool {
        switch kind {
        case .chores(let ids): return ids.map { $0.contains(chore.game.id) } ?? true
        case .sharedRooms, .everyone: return true
        }
    }

    /// Today's task and its goal for this treehouse.
    static func draw(day: String, house: String, players: Int, sharedRooms: Int, rooms: Set<String>) -> (CommunityTask, Int) {
        var rng = SeededRandom("community|\(day)|\(house)")
        let usable = pool.filter { task in
            switch task.id {
            case "cafe": return rooms.contains("cafe")
            case "everyone": return players > 1
            case "rooms": return sharedRooms > 1
            default: return true
            }
        }
        let task = usable.randomElement(using: &rng) ?? pool[0]
        return (task, task.goal(players: players, sharedRooms: sharedRooms))
    }

    func goal(players: Int, sharedRooms: Int) -> Int {
        switch kind {
        case .chores: return goals.isEmpty ? 1 : goals[min(max(players, 1), goals.count) - 1]
        case .sharedRooms: return max(sharedRooms, 1)
        case .everyone: return max(players, 1)
        }
    }
}

/// The treehouse's task for one day, as saved in cozyHouses/{code}/daily/{day}.
struct CommunityDay: Equatable {
    var day: String
    var taskID: String
    var goal: Int
    var by: [String: Int] = [:]          // player id -> chores they added
    var rooms: [String] = []             // shared rooms that got a chore (the "every shared room" task)

    var task: CommunityTask? { CommunityTask.task(taskID) }
    var title: String { task?.text(goal: goal) ?? "Chores together" }

    var count: Int {
        switch task?.kind {
        case .sharedRooms?: return rooms.count
        case .everyone?: return by.values.filter { $0 > 0 }.count
        default: return by.values.reduce(0, +)
        }
    }
    var isDone: Bool { count >= goal }
    func helped(_ uid: String) -> Bool { (by[uid] ?? 0) > 0 }
}

// MARK: - Badges

struct Badge: Identifiable {
    let id: String
    let name: String
    let detail: String            // "chores done": shown as "32 / 50 chores done"
    let stat: String              // the count in PlayerProgress.stats
    let tiers: [Int]              // bronze, silver, gold (one number: a one-off badge)
    let symbol: String

    static let tierNames = ["Bronze", "Silver", "Gold"]

    /// "busy_0" = Busy Bee bronze.
    func key(_ tier: Int) -> String { "\(id)_\(tier)" }

    static let all: [Badge] = [
        Badge(id: "busy", name: "Busy Bee", detail: "chores done", stat: "chores", tiers: [10, 50, 200], symbol: "house.fill"),
        Badge(id: "neighbour", name: "Good Neighbour", detail: "friends' plants watered", stat: "helps",
              tiers: [3, 15, 50], symbol: "heart.fill"),
        Badge(id: "leaves", name: "Leaf Catcher", detail: "leaf catches", stat: "game_leaves", tiers: [5, 25, 100],
              symbol: "leaf.fill"),
        Badge(id: "bunnies", name: "Bunny Wrangler", detail: "dust bunnies shooed", stat: "game_bunnies",
              tiers: [5, 25, 100], symbol: "hare.fill"),
        Badge(id: "deck", name: "Sparkling Deck", detail: "decks mopped", stat: "game_mop", tiers: [5, 25, 100],
              symbol: "drop.fill"),
        Badge(id: "barista", name: "Barista", detail: "orders made", stat: "game_order", tiers: [5, 25, 100],
              symbol: "cup.and.saucer.fill"),
        Badge(id: "early", name: "Early Bird", detail: "days with a chore before 9 am", stat: "earlyDays",
              tiers: [3, 15, 50], symbol: "sunrise.fill"),
        Badge(id: "daily", name: "Daily Doer", detail: "days with all 3 tasks done", stat: "allTaskDays",
              tiers: [5, 30, 100], symbol: "checklist"),
        Badge(id: "team", name: "Team Player", detail: "treehouse tasks finished", stat: "teamTasks",
              tiers: [3, 15, 50], symbol: "person.3.fill"),
        Badge(id: "collector", name: "Collector", detail: "pieces bought", stat: "bought", tiers: [10, 30, 80],
              symbol: "bag.fill"),
        Badge(id: "housewarming", name: "Housewarming", detail: "a friend moved in", stat: "housewarming", tiers: [1],
              symbol: "gift.fill"),
        Badge(id: "fullhouse", name: "Full House", detail: "three of you online at once", stat: "fullHouse",
              tiers: [1], symbol: "star.circle.fill"),
        Badge(id: "spotless", name: "Spotless", detail: "every chore done in one go", stat: "spotless", tiers: [1],
              symbol: "sparkles"),
        Badge(id: "level10", name: "Level 10", detail: "reached level 10", stat: "level10", tiers: [1],
              symbol: "rosette"),
    ]

    /// "Busy Bee (Silver)", or just the name for a one-off.
    func title(_ tier: Int) -> String { tiers.count > 1 ? "\(name) (\(Badge.tierNames[tier]))" : name }
}

// MARK: - This week's stars

struct StarCategory: Identifiable {
    let id: String              // the count in WeekTally
    let title: String
    let unit: String
    let symbol: String

    static let all: [StarCategory] = [
        StarCategory(id: "chores", title: "Busiest Bee", unit: "chores", symbol: "house.fill"),
        StarCategory(id: "helps", title: "Kindest Neighbour", unit: "helps", symbol: "heart.fill"),
        StarCategory(id: "leaves", title: "Leaf Champion", unit: "leaf catches", symbol: "leaf.fill"),
        StarCategory(id: "cafe", title: "Café Star", unit: "café chores", symbol: "cup.and.saucer.fill"),
        StarCategory(id: "xp", title: "Rising Star", unit: "XP", symbol: "sparkles"),
    ]
}

/// One week's counts for this week's stars.
struct WeekTally: Equatable {
    var id = ""
    var counts: [String: Int] = [:]

    func count(_ key: String) -> Int { counts[key] ?? 0 }

    var fields: [String: Any] { ["id": id, "counts": counts] }

    init(id: String = "", counts: [String: Int] = [:]) {
        self.id = id
        self.counts = counts
    }

    init(_ any: Any?) {
        let d = any as? [String: Any] ?? [:]
        id = d["id"] as? String ?? ""
        counts = (d["counts"] as? [String: Any] ?? [:]).compactMapValues { ($0 as? NSNumber)?.intValue }
    }
}

/// A player's XP, counts, badges and week, kept in their players/{uid} document beside the coins.
struct PlayerProgress: Equatable {
    var xp = 0
    var stats: [String: Int] = [:]
    var badges: [String] = []
    var week = WeekTally()
    var lastWeek = WeekTally()

    var level: Int { Progression.level(for: xp) }
    func stat(_ key: String) -> Int { stats[key] ?? 0 }
    func has(_ badge: String) -> Bool { badges.contains(badge) }

    /// This week's numbers (zero if the saved week is an older one).
    func tally(for week: String) -> WeekTally {
        if self.week.id == week { return self.week }
        if lastWeek.id == week { return lastWeek }
        return WeekTally(id: week)
    }

    var fields: [String: Any] {
        ["xp": xp, "level": level, "stats": stats, "badges": badges, "week": week.fields, "lastWeek": lastWeek.fields]
    }

    init() {}

    init(_ d: [String: Any]) {
        xp = (d["xp"] as? NSNumber)?.intValue ?? 0
        stats = (d["stats"] as? [String: Any] ?? [:]).compactMapValues { ($0 as? NSNumber)?.intValue }
        badges = d["badges"] as? [String] ?? []
        week = WeekTally(d["week"])
        lastWeek = WeekTally(d["lastWeek"])
    }
}
