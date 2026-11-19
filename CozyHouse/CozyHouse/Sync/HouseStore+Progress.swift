import Foundation
import FirebaseFirestore

/// Tasks, XP and badges (Rumik's doc, 18 Nov). The numbers and tables are in Config/Progression.swift.
///
/// Where things are kept:
/// - My XP, counts, badges and this week's numbers: players/{uid}, beside the coins (saveMine writes them together).
///   They belong to this treehouse: someone who leaves keeps nothing, and comes back to where they were.
/// - My three tasks today: on the phone (like the chores), per treehouse.
/// - The treehouse's task today: cozyHouses/{code}/daily/{day}, shared, everyone adds to it.
/// - This week's stars: worked out from everyone's players document.
extension HouseStore {

    // MARK: - Levels and the Shop

    var level: Int { progress.level }

    /// Can I buy this piece? Its level is reached, or I already have one.
    func isUnlocked(_ def: ItemDefinition) -> Bool {
        Progression.unlockLevel(of: def) <= level || ownCount(def) > 0
    }

    func lockedMessage(_ def: ItemDefinition) -> String {
        let need = Progression.unlockLevel(of: def)
        let left = max(0, Progression.xpFor(level: need) - progress.xp)
        return "Reach level \(need) to unlock the \(def.name.lowercased()). \(left) XP to go"
    }

    /// Unlocked since the Shop was last closed.
    func isNew(_ def: ItemDefinition) -> Bool {
        let unlock = Progression.unlockLevel(of: def)
        return unlock > shopSeenLevel && unlock <= level
    }

    func markShopSeen() {
        guard let house, level > shopSeenLevel else { return }
        shopSeenLevel = level
        UserDefaults.standard.set(level, forKey: progressKey("shopSeen", house.id))
    }

    /// Rewards waiting on the task board (for the dot on the Activities button and the board).
    var rewardsWaiting: Int { (dayTasks?.waiting ?? 0) + (canCollectCommunity ? 1 : 0) }

    // MARK: - Chores

    /// A chore was finished: coins and XP in one save, then the counts, badges, today's tasks and the treehouse's
    /// task. Sets the message on screen. Returns the XP.
    @discardableResult
    func finishChore(_ chore: Chore) -> Int {
        let xp = Progression.xp(forChore: chore)
        guard walletLoaded else { return 0 }
        var p = progress
        rollWeek(&p)
        p.xp += xp
        bump(&p.stats, "chores")
        bump(&p.stats, "game_\(chore.game.id)")
        bump(&p.week.counts, "chores")
        bump(&p.week.counts, "xp", by: xp)
        if Progression.isHelp(chore) {
            bump(&p.stats, "helps")
            bump(&p.week.counts, "helps")
        }
        if chore.game.id == "leaves" { bump(&p.week.counts, "leaves") }
        if chore.game.id == "dishes" || chore.game.id == "order" { bump(&p.week.counts, "cafe") }
        // Early Bird: once a day, a chore between the day's start and 9 am.
        let hour = Calendar.current.component(.hour, from: Date())
        let today = Int(Progression.dayKey().replacingOccurrences(of: "-", with: "")) ?? 0
        if hour >= Progression.dayStartHour, hour < 9, p.stat("lastEarlyDay") != today {
            p.stats["lastEarlyDay"] = today
            bump(&p.stats, "earlyDays")
        }
        // Spotless: nothing left waiting anywhere in the treehouse.
        if !GameConfig.allChoresReady, chores.count > 1, readyChores().isEmpty { p.stats["spotless"] = 1 }

        var next = wallet
        next.coins += chore.reward
        let badges = apply(p, wallet: next)
        let tasks = taskEvent(.chore(chore), quiet: true)
        contributeToTreehouse(chore)

        var message = "\(chore.doneStatus) · +\(chore.reward) coins · +\(xp) XP"
        if let task = tasks.first { message += " · Task done: \(task)" }
        if let badge = badges.first { message += " · New badge: \(badge)!" }
        status = message
        return xp
    }

    func noteBought() {
        guard walletLoaded else { return }
        var p = progress
        bump(&p.stats, "bought")
        let badges = apply(p)
        if let badge = badges.first { status = "New badge: \(badge)! +\(Progression.badgeXP) XP" }
    }

    // MARK: - Saving XP, badges and level-ups

    /// Saves new progress (and coins), adding any badges it has earned. Returns the names of new badges.
    @discardableResult
    func apply(_ new: PlayerProgress, wallet next: Wallet? = nil) -> [String] {
        guard walletLoaded else { return [] }
        var p = new
        let before = progress.level
        var earned: [String] = []
        for _ in 0..<2 {                      // a badge's XP can reach level 10, which is a badge too
            if p.level >= 10 { p.stats["level10"] = 1 }
            for badge in Badge.all {
                for (tier, need) in badge.tiers.enumerated() where p.stat(badge.stat) >= need && !p.has(badge.key(tier)) {
                    p.badges.append(badge.key(tier))
                    p.xp += Progression.badgeXP
                    rollWeek(&p)
                    bump(&p.week.counts, "xp", by: Progression.badgeXP)
                    earned.append(badge.title(tier))
                }
            }
        }
        progress = p
        // One save for coins and progress together (the wallet's setter belongs to HouseStore.swift).
        if let next { saveWallet(next) } else { saveMine() }
        if !earned.isEmpty { Haptics.success() }
        if p.level > before {
            levelUp = p.level
            Haptics.success()
            Sound.play("jg_win")
        }
        return earned
    }

    private func rollWeek(_ p: inout PlayerProgress) {
        let week = Progression.weekKey()
        guard p.week.id != week else { return }
        if !p.week.id.isEmpty { p.lastWeek = p.week }
        p.week = WeekTally(id: week)
    }

    private func bump(_ counts: inout [String: Int], _ key: String, by n: Int = 1) {
        counts[key] = (counts[key] ?? 0) + n
    }

    // MARK: - The day: my tasks and the treehouse's task

    func progressKey(_ name: String, _ code: String) -> String { "\(name)_\(code)_\(uid)" }

    /// Called as a treehouse opens: what's kept on the phone.
    func loadDayState(_ code: String) {
        let defaults = UserDefaults.standard
        shopSeenLevel = max(1, defaults.integer(forKey: progressKey("shopSeen", code)))
        communityCollectedDay = defaults.string(forKey: progressKey("communityCollected", code)) ?? ""
        if let data = defaults.data(forKey: progressKey("dayTasks", code)),
           let saved = try? JSONDecoder().decode(DayTasks.self, from: data) {
            dayTasks = saved
        } else {
            dayTasks = nil
        }
    }

    private func saveDayTasks() {
        guard let house, let dayTasks, let data = try? JSONEncoder().encode(dayTasks) else { return }
        UserDefaults.standard.set(data, forKey: progressKey("dayTasks", house.id))
    }

    /// New tasks at 4 am: pays anything done and not collected from the day before, draws today's three, and
    /// follows today's treehouse task. Safe to call often (the heartbeat does, and coming back to the app).
    func refreshDay() {
        guard let house else { return }
        let day = Progression.dayKey()

        if dayTasks?.day != day, walletLoaded, !rooms.isEmpty {
            payLeftovers(of: dayTasks)
            dayTasks = DayTasks(day: day, tasks: DailyTask.draw(day: day, house: house.id, uid: uid,
                                                                rooms: Set(rooms.map(\.id)),
                                                                hasFriends: house.members.count > 1))
            saveDayTasks()
        }

        if communityDayKey != day {
            if let old = community, old.day != day { payTreehouseLeftover(old) }
            communityDayKey = day
            community = nil
            communityListener?.remove()
            let ref = dailyRef(house.id).document(day)
            communityListener = ref.addSnapshotListener { [weak self] snap, error in
                let data = snap?.data()
                Task { @MainActor in
                    guard let self, self.communityDayKey == day else { return }
                    if let error { print("Treehouse task:", error.localizedDescription); return }
                    guard let data else { return }
                    let old = self.community
                    let new = Self.parseCommunity(day: day, data)
                    self.community = new
                    if let old, old.day == new.day, !old.isDone, new.isDone {
                        Haptics.success()
                        Sound.play("jg_win")
                        self.status = new.helped(self.uid) ? "The house did it! Collect your share on the task board"
                                                           : "The house did it!"
                    }
                }
            }
            createTreehouseTask(ref, day: day, house: house)
        }
    }

    /// Today's treehouse task is written once, by whoever opens the treehouse first that day.
    private func createTreehouseTask(_ ref: DocumentReference, day: String, house: House) {
        let shared = Set(GameConfig.sharedRooms.map(\.id))
        let (task, goal) = CommunityTask.draw(day: day, house: house.id, players: house.members.count,
                                              sharedRooms: shared.count, rooms: shared)
        let fields: [String: Any] = [
            "task": task.id,
            "goal": goal,
            "players": house.members.count,
            "by": [String: Int](),
            "rooms": [String](),
            "createdAt": FieldValue.serverTimestamp(),
        ]
        db.runTransaction({ transaction, errorPointer -> Any? in
            do {
                let snap = try transaction.getDocument(ref)
                if !snap.exists { transaction.setData(fields, forDocument: ref) }
            } catch {
                errorPointer?.pointee = error as NSError
            }
            return nil
        }, completion: { _, error in
            if let error { print("Treehouse task not created yet:", error.localizedDescription) }
        })
    }

    nonisolated static func parseCommunity(day: String, _ d: [String: Any]) -> CommunityDay {
        CommunityDay(day: day,
                     taskID: d["task"] as? String ?? "house",
                     goal: max(1, (d["goal"] as? NSNumber)?.intValue ?? 1),
                     by: (d["by"] as? [String: Any] ?? [:]).compactMapValues { ($0 as? NSNumber)?.intValue },
                     rooms: d["rooms"] as? [String] ?? [])
    }

    /// A chore that counts adds 1 to today's treehouse task.
    private func contributeToTreehouse(_ chore: Chore) {
        guard let house, let today = community, today.day == Progression.dayKey(), let task = today.task,
              task.counts(chore) else { return }
        var fields: [AnyHashable: Any] = ["by.\(uid)": FieldValue.increment(Int64(1))]
        if case .sharedRooms = task.kind {
            guard rooms.first(where: { $0.id == chore.roomID })?.kind == .shared else { return }
            fields["rooms"] = FieldValue.arrayUnion([chore.roomID])
        }
        dailyRef(house.id).document(today.day).updateData(fields, completion: report)
    }

    // MARK: - My tasks

    /// Something happened that a task might count. Returns the tasks it finished. `quiet`: the caller shows the message.
    @discardableResult
    func taskEvent(_ event: TaskEvent, quiet: Bool = false) -> [String] {
        refreshDay()
        guard var today = dayTasks, today.day == Progression.dayKey() else { return [] }
        var finished: [String] = []
        for id in today.tasks {
            guard let task = DailyTask.task(id), !today.isDone(id), task.counts(event) else { continue }
            today.progress[id] = today.count(id) + 1
            if today.isDone(id) { finished.append(task.title) }
        }
        guard today != dayTasks else { return [] }
        dayTasks = today
        saveDayTasks()
        if !finished.isEmpty {
            Haptics.success()
            if !quiet { status = "Task done: \(finished[0]). Collect it on the task board" }
        }
        return finished
    }

    func collectTask(_ id: String) {
        guard var today = dayTasks, today.isDone(id), !today.isCollected(id), walletLoaded else { return }
        today.collected.append(id)
        dayTasks = today
        saveDayTasks()
        var p = progress
        rollWeek(&p)
        p.xp += Progression.taskXP
        bump(&p.week.counts, "xp", by: Progression.taskXP)
        var next = wallet
        next.coins += Progression.taskCoins
        let badges = apply(p, wallet: next)
        Sound.play("deco_tick")
        status = "+\(Progression.taskCoins) coins · +\(Progression.taskXP) XP" + (badges.first.map { " · New badge: \($0)!" } ?? "")
    }

    /// All three done: the bonus.
    func collectBonus() {
        guard var today = dayTasks, today.allDone, !today.bonusCollected, walletLoaded else { return }
        today.bonusCollected = true
        dayTasks = today
        saveDayTasks()
        var p = progress
        rollWeek(&p)
        p.xp += Progression.allTasksXP
        bump(&p.week.counts, "xp", by: Progression.allTasksXP)
        bump(&p.stats, "allTaskDays")
        var next = wallet
        next.coins += Progression.allTasksCoins
        let badges = apply(p, wallet: next)
        Sound.play("jg_win")
        status = "All three done! +\(Progression.allTasksCoins) coins · +\(Progression.allTasksXP) XP"
            + (badges.first.map { " · New badge: \($0)!" } ?? "")
    }

    /// One swap a day, for a task not done yet.
    func swapTask(_ id: String) {
        guard let house, var today = dayTasks, !today.swapped, !today.isDone(id),
              let index = today.tasks.firstIndex(of: id),
              let replacement = DailyTask.swap(id, keeping: today.tasks, day: today.day, uid: uid, rooms: Set(rooms.map(\.id)),
                                       hasFriends: house.members.count > 1) else {
            status = "No other task to swap for today"
            return
        }
        today.tasks[index] = replacement
        today.progress[id] = nil
        today.swapped = true
        dayTasks = today
        saveDayTasks()
    }

    /// Yesterday's done tasks that weren't collected are paid when the day turns over.
    private func payLeftovers(of old: DayTasks?) {
        guard let old, walletLoaded else { return }
        let tasks = old.tasks.filter { old.isDone($0) && !old.isCollected($0) }.count
        let bonus = old.allDone && !old.bonusCollected
        guard tasks > 0 || bonus else { return }
        var p = progress
        rollWeek(&p)
        let xp = tasks * Progression.taskXP + (bonus ? Progression.allTasksXP : 0)
        p.xp += xp
        bump(&p.week.counts, "xp", by: xp)
        if bonus { bump(&p.stats, "allTaskDays") }
        let coins = tasks * Progression.taskCoins + (bonus ? Progression.allTasksCoins : 0)
        var next = wallet
        next.coins += coins
        apply(p, wallet: next)
        status = "Yesterday's tasks, collected for you: +\(coins) coins · +\(xp) XP"
    }

    // MARK: - The treehouse's task

    var canCollectCommunity: Bool {
        guard let today = community else { return false }
        return today.isDone && today.helped(uid) && communityCollectedDay != today.day
    }

    func collectCommunity() {
        guard let house, let today = community, canCollectCommunity, walletLoaded else { return }
        markCommunityCollected(today.day, house: house.id)
        var p = progress
        rollWeek(&p)
        p.xp += Progression.communityXP
        bump(&p.week.counts, "xp", by: Progression.communityXP)
        bump(&p.stats, "teamTasks")
        var next = wallet
        next.coins += Progression.communityCoins
        let badges = apply(p, wallet: next)
        Sound.play("jg_win")
        status = "Thanks for helping! +\(Progression.communityCoins) coins · +\(Progression.communityXP) XP"
            + (badges.first.map { " · New badge: \($0)!" } ?? "")
    }

    private func markCommunityCollected(_ day: String, house code: String) {
        communityCollectedDay = day
        UserDefaults.standard.set(day, forKey: progressKey("communityCollected", code))
    }

    /// Still open at midnight's turn of the day: an unclaimed share is paid.
    private func payTreehouseLeftover(_ old: CommunityDay) {
        guard let house, old.isDone, old.helped(uid), communityCollectedDay != old.day, walletLoaded else { return }
        markCommunityCollected(old.day, house: house.id)
        var p = progress
        rollWeek(&p)
        p.xp += Progression.communityXP
        bump(&p.week.counts, "xp", by: Progression.communityXP)
        bump(&p.stats, "teamTasks")
        var next = wallet
        next.coins += Progression.communityCoins
        apply(p, wallet: next)
    }

    // MARK: - Things the listeners notice

    func progressArrived() {
        checkOneOffBadges()
        refreshDay()
    }

    func houseChanged() {
        checkOneOffBadges()
        refreshDay()
    }

    func presenceChanged() {
        checkOneOffBadges()
        noteFriendNearby()
    }

    func noteRoomEntered() {
        guard let room = currentRoom else { return }
        if room.kind == .bedroom, room.ownerID != uid { taskEvent(.visitFriend) }
        noteFriendNearby()
    }

    /// A friend who's online is in the room I'm in.
    private func noteFriendNearby() {
        guard let house, let roomID = currentRoomID else { return }
        let here = presence.values.contains {
            $0.id != uid && house.members.contains($0.id) && $0.isOnline && $0.roomID == roomID
        }
        if here { taskEvent(.together) }
    }

    /// Housewarming (a friend moved in) and Full House (three of you online).
    private func checkOneOffBadges() {
        guard let house, walletLoaded else { return }
        var p = progress
        if house.members.count >= 2, p.stat("housewarming") == 0 { p.stats["housewarming"] = 1 }
        let online = presence.values.filter { $0.id != uid && house.members.contains($0.id) && $0.isOnline }.count + 1
        if online >= 3, p.stat("fullHouse") == 0 { p.stats["fullHouse"] = 1 }
        guard p != progress else { return }
        let badges = apply(p)
        if let badge = badges.first { status = "New badge: \(badge)! +\(Progression.badgeXP) XP" }
    }

    // MARK: - This week's stars

    /// A player's numbers for a week (mine from my own latest copy).
    func tally(of player: String, week: String) -> WeekTally {
        (player == uid ? progress : everyone[player] ?? PlayerProgress()).tally(for: week)
    }

    /// The star(s) of a category: everyone tied for the most (nobody if it's all zero).
    func stars(_ category: StarCategory, week: String) -> (players: [String], count: Int) {
        guard let house else { return ([], 0) }
        let counts = house.members.map { ($0, tally(of: $0, week: week).count(category.id)) }
        let best = counts.map(\.1).max() ?? 0
        guard best > 0 else { return ([], 0) }
        return (counts.filter { $0.1 == best }.map(\.0), best)
    }

    /// Once a week, after everyone's numbers arrive: last week's Busiest Bee.
    func everyoneArrived() {
        guard let house, house.members.count > 1 else { return }
        let lastWeek = Progression.lastWeekKey()
        let key = progressKey("starsShown", house.id)
        guard UserDefaults.standard.string(forKey: key) != lastWeek else { return }
        let bee = stars(StarCategory.all[0], week: lastWeek)
        guard let first = bee.players.first else { return }
        UserDefaults.standard.set(lastWeek, forKey: key)
        let who = bee.players.count > 1 ? "You all" : (first == uid ? "You" : house.name(of: first))
        status = "Last week \(who) \(bee.players.count > 1 || first == uid ? "were" : "was") the Busiest Bee!"
    }
}
