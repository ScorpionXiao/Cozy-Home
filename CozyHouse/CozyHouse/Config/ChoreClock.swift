import Foundation

/// When a done chore is waiting again (Shannon, 16 Nov: option B in ios-dev-class-final/big-deck-plaza-and-chores.html).
/// A chore comes back `GameConfig.choreBack` after you do it, and every chore is fresh again each morning at
/// `GameConfig.choreMorningHour` (the phone's own time), so there's something to do at the start of each day without
/// any streak or penalty for missing one. Plain functions of dates, so they can be checked on their own.
enum ChoreClock {
    /// The last morning refresh at or before `now`.
    static func lastMorning(before now: Date, hour: Int = GameConfig.choreMorningHour,
                            calendar: Calendar = .current) -> Date {
        let today = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: now) ?? now
        return today <= now ? today : (calendar.date(byAdding: .day, value: -1, to: today) ?? today)
    }

    /// The first morning refresh after `date`.
    static func nextMorning(after date: Date, hour: Int = GameConfig.choreMorningHour,
                            calendar: Calendar = .current) -> Date {
        let last = lastMorning(before: date, hour: hour, calendar: calendar)
        return calendar.date(byAdding: .day, value: 1, to: last) ?? date.addingTimeInterval(24 * 60 * 60)
    }

    /// When a chore done at `done` turns up again: after the wait, or at the next morning, whichever comes first.
    static func readyAgain(doneAt done: Date, wait: TimeInterval = GameConfig.choreBack,
                           hour: Int = GameConfig.choreMorningHour, calendar: Calendar = .current) -> Date {
        min(done.addingTimeInterval(wait), nextMorning(after: done, hour: hour, calendar: calendar))
    }

    static func isReady(doneAt done: Date?, now: Date, wait: TimeInterval = GameConfig.choreBack,
                        hour: Int = GameConfig.choreMorningHour, calendar: Calendar = .current) -> Bool {
        guard let done else { return true }
        return now >= readyAgain(doneAt: done, wait: wait, hour: hour, calendar: calendar)
    }
}
